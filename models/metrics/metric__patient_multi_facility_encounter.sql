-- metric__patient_multi_facility_encounter -- D5 metric view for the patient multi-facility
-- encounter indicator registered in documentations/metrics/ehr_use.yml:
-- patient_multi_facility_encounter.
--
-- One row per patient with clinical encounters at two or more facilities, dated to the start of
-- the first encounter at a second facility, so a running total gives the patients seen at more
-- than one facility.
--
-- The registry carries the definition; this model is its implementation.
-- See specs/dbt-model/metric__patient_multi_facility_encounter.md for BL-001..BL-005.

with visit_occurrence as (
    select * from {{ ref('clinical__visit_occurrence') }}
),

person as (
    select * from {{ ref('clinical__person') }}
),

locations as (
    select * from {{ ref('locations') }}
),

-- BL-001: clinical encounters only, by the encounter's own type, with the facility each one
-- is attributed to (BL-003)
clinical_encounters as (
    select
        vo.person_id,
        vo.visit_occurrence_id,
        vo.visit_start_datetime,
        loc.facility_id
    from visit_occurrence vo
    join locations loc
        on loc.id = vo.care_site_id
    where vo.visit_source_value in ('admission', 'clinic', 'emergency', 'observation', 'triage')
),

-- BL-002: each encounter beside the facility of the patient's first clinical encounter,
-- ordered by start time then encounter id
ordered as (
    select
        ce.*,
        first_value(ce.facility_id) over (
            partition by ce.person_id
            order by ce.visit_start_datetime, ce.visit_occurrence_id
        ) as first_facility_id,
        row_number() over (
            partition by ce.person_id
            order by ce.visit_start_datetime, ce.visit_occurrence_id
        ) as encounter_number
    from clinical_encounters ce
),

-- BL-002: the first encounter at a facility other than the first one -- every earlier encounter
-- was at the first facility, so this is the first at a second facility
second_facility as (
    select distinct on (person_id)
        person_id,
        visit_start_datetime,
        facility_id
    from ordered
    where facility_id is distinct from first_facility_id
    order by person_id, encounter_number
)

-- D5 wide format: value_boolean is unused by this metric
select
    'patient_multi_facility_encounter'::text as metric_id,
    null::text as variant_id,
    sf.person_id::varchar as subject_id,
    -- BL-002
    sf.visit_start_datetime::date as period_start,
    null::date as period_end,
    'day'::text as period_granularity,
    1::numeric as value_numeric,
    null::boolean as value_boolean,
    -- BL-003
    sf.facility_id,
    -- BL-004
    pr.gender_source_value as sex,
    -- BL-004: age in whole years at period_start; the NULL rule lives in the macro
    {{ age_years('sf.visit_start_datetime::date', 'pr') }} as age_years
from second_facility sf
join person pr
    on pr.person_id = sf.person_id
