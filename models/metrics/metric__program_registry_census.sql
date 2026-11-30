{%- set network = none -%}
-- See specs/dbt-model/metric__program_registry_census.md for the BL clauses this module implements.
-- metric__program_registry_census -- D5 metric view for the program registry census indicator
-- registered in documentations/metrics/program_registry.yml: program_registry_census.
-- Spec: specs/dbt-model/metric__program_registry_census.md (BL-001..BL-012).
--
-- Point-in-time grain: one row per enrolment per complete month in which the enrolment was
-- active at the month end, value_numeric 1. Summing it within one registry_code and month is the
-- caseload at that month end -- "currently on the registry" -- and grouping by
-- clinical_status_code gives the status mix over time.
--
-- patient_program_registrations is updated in place, so the state at a past month end is read
-- from int__registration_status_history rather than from the registration as it stands now.
--
-- Registry-agnostic like metric__program_registry_enrolment: every registry is emitted, keyed by
-- registry_code, so one data table serves an RHD register, an HIV cascade and an NCD register.

with episodes as (
    select * from {{ partition_ref('clinical__episode', network) }}
),

status_history as (
    select * from {{ partition_ref('int__registration_status_history', network) }}
),

clinical_statuses as (
    select * from {{ ref('program_registry_clinical_statuses') }}
),

person as (
    select * from {{ ref('clinical__person') }}
),

-- BL-002: the reporting horizon, the last complete month. A partial current month would read as
-- a fall in the caseload, so it is never emitted.
--
-- The horizon is a var so a backfill can be reproduced and a unit test can assert a fixed set of
-- months: left unset it is the last complete month, which moves with the calendar.
{% set spine_end = var('program_registry_census_spine_end', none) %}
{% set spine_start = var('program_registry_census_spine_start', '2000-01-01') %}
bounds as (
    select
        {% if spine_end -%}
        date_trunc('month', date '{{ spine_end }}')::date as last_month
        {%- else -%}
            (date_trunc('month', current_date) - interval '1 month')::date as last_month
        {%- endif %}
),

-- BL-003: every month from the one the enrolment began in. Whether the enrolment was still
-- active in a month is read from the history below, not from the episode boundaries, so a
-- registration removed and later reactivated drops out for the months it was removed.
--
-- BL-013: months are generated per enrolment, from its own first month and never from before
-- the spine start, so one mistyped enrolment date cannot stretch the spine for every registry.
episode_months as (
    select
        e.episode_id,
        m.month_start::date as month_start,
        (m.month_start + interval '1 month' - interval '1 day')::date as month_end,
        -- the exclusive upper bound every "as at the month end" comparison is written against,
        -- so a change logged at 23:59 on the last day still counts in that month
        (m.month_start + interval '1 month')::timestamp as next_month_start
    from episodes e
    cross join bounds b
    cross join lateral generate_series(
        greatest(date_trunc('month', e.episode_start_datetime), timestamp '{{ spine_start }}'),
        b.last_month::timestamp,
        interval '1 month'
    ) as m (month_start)
),

-- BL-004: the state as at the month end is the latest history entry logged before the next
-- month began. change_number breaks a tie between a logged change and the synthetic
-- current-state row that share an instant, the same way the history orders them.
--
-- An equi-join on the enrolment with one pick per month, rather than a lookup per row: the
-- history is an inlined CTE with no index, so a per-row lookup rescans it for every month.
as_at_month_end as (
    select distinct on (em.episode_id, em.month_start)
        em.*,
        sh.registration_status,
        sh.clinical_status_id,
        sh.history_source
    from episode_months em
    left join status_history sh
        on
            em.episode_id = sh.episode_id
            and sh.logged_at < em.next_month_start
    order by em.episode_id asc, em.month_start asc, sh.logged_at_utc desc, sh.change_number desc
),

-- BL-005: a month before the first history entry -- an enrolment created before the change
-- log's coverage floor (Tamanu 2.33.0) and first changed after it -- has nothing recorded as at
-- its end, so the earliest recorded state is carried back to the enrolment
--
-- BL-007: an enrolment removed before 2.33.0 with nothing logged since has only an inactive
-- current-state row, so it reads inactive in every month and is counted in none
first_known as (
    select distinct on (episode_id)
        episode_id,
        registration_status,
        clinical_status_id
    from status_history
    order by episode_id, change_number
),

resolved as (
    select
        a.episode_id,
        a.month_start,
        a.month_end,
        case when a.history_source is null then fk.registration_status else a.registration_status end
            as registration_status,
        case when a.history_source is null then fk.clinical_status_id else a.clinical_status_id end
            as clinical_status_id,
        -- BL-006: how the state was read, so a consumer can size how much of a month rests on
        -- the current-state fallback or the carry-back rather than on a logged change
        case a.history_source
            when 'change log' then 'change log'
            when 'current' then 'current state'
            else 'carried back'
        end as state_basis
    from as_at_month_end a
    left join first_known fk on fk.episode_id = a.episode_id
)

select
    'program_registry_census'::text as metric_id,
    null::text as variant_id,
    r.episode_id::varchar as subject_id,
    r.month_start as period_start,
    r.month_end as period_end,
    'month'::text as period_granularity,
    -- BL-001: one active enrolment per row, so the count contribution is always 1
    1::numeric as value_numeric,
    null::boolean as value_boolean,

    -- BL-008: which registry, by its stable code
    e.episode_source_value as registry_code,
    e.episode_source_name as registry_name,

    -- BL-004: the clinical status held at the month end, not the one held now. Nullable: an
    -- enrolment with no status set has no cascade position
    cs.code as clinical_status_code,
    cs.name as clinical_status,
    r.state_basis,

    -- BL-009: flow flags, so new enrolments and time on the registry read from the same rows as
    -- the caseload
    (date_trunc('month', e.episode_start_datetime)::date = r.month_start) as is_new_enrolment,
    (
        (extract(year from r.month_start) - extract(year from e.episode_start_datetime)) * 12
        + extract(month from r.month_start) - extract(month from e.episode_start_datetime)
    )::int as months_since_enrolment,

    -- BL-010: Tamanu keeps only where the patient is followed now, so that is applied to every
    -- month. The registering facility does not change over the enrolment
    e.currently_at_type,
    e.currently_at_id,
    e.care_site_id as facility_id,

    p.gender_source_value as sex,
    -- BL-011: age in whole years at the month end, unbanded -- the consumer's data table bands it
    {{ age_years('r.month_end', 'p') }} as age_years

from resolved r
join episodes e on e.episode_id = r.episode_id
join person p on p.person_id = e.person_id
left join clinical_statuses cs on cs.id = r.clinical_status_id
-- BL-003: on the registry at the month end. An inactive registration is off the registry for
-- the months it was inactive, whatever the episode boundaries say
where r.registration_status = 'active'
