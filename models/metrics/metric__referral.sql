-- metric__referral -- D5 metric view for the referral indicator registered in
-- documentations/metrics/ehr_use.yml: referral.
--
-- Referrals, one row per referral, dated to the day its referral form was completed, with its
-- status and whether it was completed. Facility is that of the initiating encounter's
-- clinical__visit_detail segment active at the referral.
--
-- The registry carries the definition; this model is its implementation.
-- See specs/dbt-model/metric__referral.md for BL-001..BL-005.

with referrals as (
    select * from {{ ref('referrals') }}
),

survey_responses as (
    select * from {{ ref('survey_responses') }}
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

-- BL-001: referrals with an initiating encounter.
-- BL-002: dated by the referral form's completion; no form or no completion time, no row.
events as (
    select
        r.id as event_id,
        r.initiating_encounter_id as visit_occurrence_id,
        sr.end_datetime as event_datetime,
        r.status as referral_status
    from referrals r
    join survey_responses sr
        on sr.id = r.survey_response_id
    where r.initiating_encounter_id is not null
        and sr.end_datetime is not null
),

-- BL-003: the initiating encounter's segment active at the referral, with the first-segment clamp
active_segment as (
    {{ visit_detail__active_segment('events', 'event_id', 'event_datetime') }}
),

event_rows as (
    select
        e.event_id,
        e.event_datetime,
        e.referral_status,
        loc.facility_id,
        pr.gender_source_value as sex,
        -- BL-004: age in whole years at the event date; the NULL rule lives in the macro
        {{ age_years('e.event_datetime::date', 'pr') }} as age_years
    from events e
    -- BL-003: inner join -- a referral whose encounter has no segment is excluded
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
    'referral'::text as metric_id,
    null::text as variant_id,
    event_id::varchar as subject_id,
    -- BL-002
    event_datetime::date as period_start,
    null::date as period_end,
    'day'::text as period_granularity,
    1::numeric as value_numeric,
    null::boolean as value_boolean,
    coalesce(referral_status, 'Not recorded') as referral_status,
    -- BL-004
    coalesce(referral_status = 'completed', false) as is_completed,
    facility_id,
    sex,
    age_years
from event_rows
