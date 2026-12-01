-- metric__note -- D5 metric view for the note indicator registered in
-- documentations/metrics/ehr_use.yml: note.
--
-- Notes recorded on encounters, one row per note, an edited note counted once, dated to the day
-- of its current revision. Facility is that of the clinical__visit_detail segment active at the
-- note's time, the attribution the other event metrics use.
--
-- The registry carries the definition; this model is its implementation.
-- See specs/dbt-model/metric__note.md for BL-001..BL-005.

with notes as (
    select * from {{ ref('notes') }}
),

visit_detail as (
    select * from {{ ref('clinical__visit_detail') }}
),

person as (
    select * from {{ ref('clinical__person') }}
),

locations as (
    select * from {{ ref('locations') }}
),

-- BL-001: notes on encounters only. Ranked within the revision chain before any other filter,
-- since a revision stays on its root's record.
ranked_notes as (
    select
        coalesce(n.updated_note_id, n.id) as root_note_id,
        n.record_id as visit_occurrence_id,
        n.datetime as event_datetime,
        -- BL-002
        {{ notes__revision_rank('n') }} as revision_rank
    from notes n
    where n.record_type = 'Encounter'
),

-- BL-002: the current revision of each chain, identified by the chain's original note id
events as (
    select
        root_note_id as event_id,
        visit_occurrence_id,
        event_datetime
    from ranked_notes
    where revision_rank = 1
),

-- BL-003: the segment active at the note's own time, with the first-segment clamp
active_segment as (
    {{ visit_detail__active_segment('events', 'event_id', 'event_datetime') }}
),

event_rows as (
    select
        e.event_id,
        e.event_datetime,
        loc.facility_id,
        -- BL-004
        pr.gender_source_value as sex,
        -- BL-004: age in whole years at the event date; the NULL rule lives in the macro
        {{ age_years('e.event_datetime::date', 'pr') }} as age_years
    from events e
    -- BL-003: inner join -- a note whose encounter has no segment is excluded
    join active_segment s
        on s.event_id = e.event_id
    join visit_detail vd
        on vd.visit_detail_id = s.visit_detail_id
    join person pr
        on pr.person_id = vd.person_id
    join locations loc
        on loc.id = vd.care_site_id
)

-- D5 wide format: value_boolean is unused by this metric
select
    'note'::text as metric_id,
    null::text as variant_id,
    event_id::varchar as subject_id,
    -- BL-002
    event_datetime::date as period_start,
    null::date as period_end,
    'day'::text as period_granularity,
    1::numeric as value_numeric,
    null::boolean as value_boolean,
    facility_id,
    sex,
    age_years
from event_rows
