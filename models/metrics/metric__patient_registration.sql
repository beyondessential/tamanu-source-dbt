-- metric__patient_registration -- D5 metric view for the patient registration indicator
-- registered in documentations/metrics/ehr_use.yml: patient_registration.
--
-- Patients registered in Tamanu, one row per patient, dated to the day the patient record was
-- created -- the registration date ds__patients reports.
--
-- The registry carries the definition; this model is its implementation.
-- See specs/dbt-model/metric__patient_registration.md for BL-001..BL-005.

with patients as (
    select * from {{ ref('patients') }}
),

person as (
    select * from {{ ref('clinical__person') }}
)

-- D5 wide format: value_boolean is unused by this metric
select
    'patient_registration'::text as metric_id,
    null::text as variant_id,
    -- BL-001
    p.id::varchar as subject_id,
    -- BL-002: created_datetime is already deployment-local in the base
    p.created_datetime::date as period_start,
    null::date as period_end,
    'day'::text as period_granularity,
    1::numeric as value_numeric,
    null::boolean as value_boolean,
    -- BL-003: a patient has no registering facility
    null::varchar as facility_id,
    -- BL-004
    pr.gender_source_value as sex,
    -- BL-004: age in whole years at period_start; the NULL rule lives in the macro
    {{ age_years('p.created_datetime::date', 'pr') }} as age_years
from patients p
join person pr
    on pr.person_id = p.id
