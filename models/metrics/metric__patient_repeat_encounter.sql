-- metric__patient_repeat_encounter -- D5 metric view for the patient repeat encounter indicator
-- registered in documentations/metrics/ehr_use.yml: patient_repeat_encounter.
--
-- One row per patient with at least two clinical encounters, dated to the start of the second,
-- so a running total gives the patients with more than one clinical encounter.
--
-- The registry carries the definition; this model is its implementation.
-- See specs/dbt-model/metric__patient_repeat_encounter.md for BL-001..BL-005.

with visit_occurrence as (
    select * from {{ ref('clinical__visit_occurrence') }}
),

person as (
    select * from {{ ref('clinical__person') }}
),

locations as (
    select * from {{ ref('locations') }}
),

-- BL-001: clinical encounters only, by the encounter's own type
clinical_encounters as (
    select
        vo.person_id,
        vo.visit_occurrence_id,
        vo.visit_start_datetime,
        vo.care_site_id,
        -- BL-002: ordered by start time, then encounter id
        row_number() over (
            partition by vo.person_id
            order by vo.visit_start_datetime, vo.visit_occurrence_id
        ) as encounter_number
    from visit_occurrence vo
    where vo.visit_source_value in ('admission', 'clinic', 'emergency', 'observation', 'triage')
)

-- D5 wide format: value_boolean is unused by this metric
select
    'patient_repeat_encounter'::text as metric_id,
    null::text as variant_id,
    ce.person_id::varchar as subject_id,
    -- BL-002
    ce.visit_start_datetime::date as period_start,
    null::date as period_end,
    'day'::text as period_granularity,
    1::numeric as value_numeric,
    null::boolean as value_boolean,
    -- BL-003: the second encounter's location's facility
    loc.facility_id,
    -- BL-004
    pr.gender_source_value as sex,
    -- BL-004: age in whole years at period_start; the NULL rule lives in the macro
    {{ age_years('ce.visit_start_datetime::date', 'pr') }} as age_years
from clinical_encounters ce
join locations loc
    on loc.id = ce.care_site_id
join person pr
    on pr.person_id = ce.person_id
where ce.encounter_number = 2
