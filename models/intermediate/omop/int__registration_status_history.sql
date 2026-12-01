-- int__registration_status_history -- one row per recorded change to a program registration,
-- carrying the registration and clinical status as at that change.
--
-- patient_program_registrations is updated in place: its id is a deterministic composite of
-- patient and registry, so the table holds current state and a patient's passage through the
-- clinical status list survives only in the change log. Retention and loss-to-follow-up are
-- questions about transitions, so the history has to be modelled for them to be answerable.
--
-- Ephemeral, so this is inlined into each consumer and materialises nothing.
--
-- Spec: specs/dbt-model/clinical__episode.md, BL-012..BL-016.

with change_logs as (
    select * from {{ ref('patient_program_registrations_change_logs') }}
),

-- BL-012: entries are scoped to the registrations clinical__episode models, read from the
-- model that defines that population rather than rebuilt here (BL-026). An enrolment recorded
-- in error is a data-entry mistake, and so is the passage through the statuses that led to it;
-- merged-away patients are already excluded upstream
enrolments as (
    select
        enrolment_id as id,
        person_id as patient_id,
        program_registry_id,
        enrolment_datetime as datetime,
        registration_status,
        clinical_status_id,
        registered_by_id
    from {{ ref('int__program_enrolments') }}
    where registration_status != 'recordedInError'
),

-- BL-013: every logged change, valued as at the change, read from the logged record snapshot.
-- BL-015: the base model floors coverage at Tamanu 2.33.0, so a registration changed before
-- that release has no history for the change.
-- BL-016: sourced only from bases/, which also excludes the test patient
logged as (
    select
        cl.id as episode_id,
        cl.patient_id as person_id,
        cl.program_registry_id,
        cl.logged_at,
        -- this release's change-log base has no UTC column: convert the local time
        (cl.logged_at at time zone '{{ var("timezone") }}') at time zone 'UTC' as logged_at_utc,
        cl.registration_status,
        cl.clinical_status_id,
        cl.updated_by_user_id as changed_by_provider_id,
        'change log' as history_source
    from change_logs cl
    join enrolments e on e.id = cl.id
),

-- BL-012: one row per registration per logged moment. Two entries written at the same instant
-- are one change as far as the history is concerned, which is what keeps AC-013 true within
-- the logged rows. The instant is the UTC one: local logged_at repeats an hour at a DST
-- fall-back, so it would merge two changes an hour apart and misorder the rest
logged_deduplicated as (
    select distinct on (episode_id, logged_at_utc)
        episode_id,
        person_id,
        program_registry_id,
        logged_at,
        logged_at_utc,
        registration_status,
        clinical_status_id,
        changed_by_provider_id,
        history_source
    from logged
    order by episode_id, logged_at_utc, changed_by_provider_id
),

last_logged as (
    select distinct on (episode_id)
        episode_id,
        logged_at as last_logged_at,
        logged_at_utc as last_logged_at_utc,
        registration_status as last_logged_status,
        clinical_status_id as last_logged_clinical_status_id
    from logged_deduplicated
    order by episode_id asc, logged_at_utc desc
),

-- BL-014: current state, so a status held now is visible without joining back to
-- clinical__episode -- and so a registration whose changes predate the log's coverage floor
-- still has history (BL-015). Stamped at or after the last logged change so it sorts last.
--
-- Where nothing was logged this falls back to the enrolment datetime, which is a placement
-- rather than an observed change: nothing is known about when the registration reached this
-- state. A consumer asking *when* a transition happened must filter on
-- history_source = 'change log' -- clinical__episode does, for BL-004/BL-006
current_state as (
    select
        r.id as episode_id,
        r.patient_id as person_id,
        r.program_registry_id,
        greatest(r.datetime, coalesce(l.last_logged_at, r.datetime)) as logged_at,
        -- the UTC sort key of whichever instant greatest() chose. The enrolment datetime is a
        -- local wall-clock value, so it is converted through the deployment's timezone
        case
            when l.last_logged_at >= r.datetime then l.last_logged_at_utc
            else (r.datetime at time zone '{{ var("timezone") }}') at time zone 'UTC'
        end as logged_at_utc,
        r.registration_status,
        r.clinical_status_id,
        r.registered_by_id as changed_by_provider_id,
        'current' as history_source,
        l.last_logged_at,
        l.last_logged_at_utc,
        -- the log's latest snapshot should already be current state, since the log is written
        -- on update. Where it is not, the table is what the registration says it is now
        (
            r.registration_status is distinct from l.last_logged_status
            or r.clinical_status_id is distinct from l.last_logged_clinical_status_id
        ) as diverges_from_log
    from enrolments r
    left join last_logged l on l.episode_id = r.id
),

-- BL-014: where the latest logged entry already says what the registration says now, that
-- entry *is* current state and names the user who acted, so the synthetic row is redundant and
-- dropped. Where the two disagree -- a log that has lost an entry -- both are kept: the logged
-- change is a real, attributed change that BL-004 may need to draw an episode end from, and
-- the synthetic row carries the divergence so it shows in the history rather than making
-- AC-015 a build failure. The two share a logged_at and are told apart by history_source,
-- which is what AC-013 is keyed on
retained_current_state as (
    select
        episode_id,
        person_id,
        program_registry_id,
        logged_at,
        logged_at_utc,
        registration_status,
        clinical_status_id,
        changed_by_provider_id,
        history_source
    from current_state
    where diverges_from_log
        or last_logged_at is null
        or logged_at_utc != last_logged_at_utc
),

combined as (
    select * from logged_deduplicated
    union all
    select * from retained_current_state
)

select
    episode_id,
    person_id,
    program_registry_id,
    logged_at,
    -- sort-only: order the history by this, not the local logged_at (BL-012)
    logged_at_utc,
    registration_status,
    clinical_status_id,
    changed_by_provider_id,
    history_source,
    -- current state sorts after the logged change it shares an instant with, so the history's
    -- last word is what the registration says now (BL-014, AC-015)
    row_number() over (
        partition by episode_id
        order by logged_at_utc, case when history_source = 'current' then 1 else 0 end
    ) as change_number
from combined
