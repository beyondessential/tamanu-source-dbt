-- metric__survey_response -- D5 metric view for the survey response indicator registered in
-- documentations/metrics/ehr_use.yml: survey_response.
--
-- Survey responses submitted on an encounter, one row per response, dated to the day it was
-- completed and carrying its survey type, so a consumer counts forms, referral forms or vitals
-- by filtering on survey_type. Facility is that of the clinical__visit_detail segment active
-- when the response was completed.
--
-- The registry carries the definition; this model is its implementation.
-- See specs/dbt-model/metric__survey_response.md for BL-001..BL-005.

with survey_responses as (
    select * from {{ ref('survey_responses') }}
),

surveys as (
    select * from {{ ref('surveys') }}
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

-- BL-001: every response with an encounter, of every survey type.
-- BL-002: a response with no completion time is excluded.
events as (
    select
        sr.id as event_id,
        sr.encounter_id as visit_occurrence_id,
        sr.end_datetime as event_datetime,
        s.survey_type
    from survey_responses sr
    join surveys s
        on s.id = sr.survey_id
    where sr.encounter_id is not null
        and sr.end_datetime is not null
),

-- BL-003: the segment active at the response's completion, with the first-segment clamp
active_segment as (
    {{ visit_detail__active_segment('events', 'event_id', 'event_datetime') }}
),

event_rows as (
    select
        e.event_id,
        e.event_datetime,
        e.survey_type,
        loc.facility_id,
        -- BL-004
        pr.gender_source_value as sex,
        -- BL-004: age in whole years at the event date; the NULL rule lives in the macro
        {{ age_years('e.event_datetime::date', 'pr') }} as age_years
    from events e
    -- BL-003: inner join -- a response whose encounter has no segment is excluded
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
    'survey_response'::text as metric_id,
    null::text as variant_id,
    event_id::varchar as subject_id,
    -- BL-002
    event_datetime::date as period_start,
    null::date as period_end,
    'day'::text as period_granularity,
    1::numeric as value_numeric,
    null::boolean as value_boolean,
    survey_type,
    facility_id,
    sex,
    age_years
from event_rows
