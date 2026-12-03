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

patients_metadata as (
    select * from {{ ref('patients_metadata') }}
),

person as (
    select * from {{ ref('clinical__person') }}
),

-- BL-002: the earliest change-log time, as the legacy model dated patients. It is a timestamptz,
-- so convert it to deployment-local time before taking the date. A patient the change log never
-- recorded (a deployment that does not log patients, say) falls back to the record's own
-- creation time, which the base already holds in deployment-local time.
registrations as (
    select
        p.id as person_id,
        coalesce(
            (pm.created_datetime at time zone '{{ var("timezone") }}')::date,
            p.created_datetime::date
        ) as registration_date
    from patients p
    left join patients_metadata pm
        on pm.id = p.id
)

-- D5 wide format: value_boolean is unused by this metric
select
    'patient_registration'::text as metric_id,
    null::text as variant_id,
    -- BL-001
    r.person_id::varchar as subject_id,
    -- BL-002
    r.registration_date as period_start,
    null::date as period_end,
    'day'::text as period_granularity,
    1::numeric as value_numeric,
    null::boolean as value_boolean,
    -- BL-003: a patient has no registering facility
    null::varchar as facility_id,
    -- BL-004
    pr.gender_source_value as sex,
    -- BL-004: age in whole years at period_start; the NULL rule lives in the macro
    {{ age_years('r.registration_date', 'pr') }} as age_years
from registrations r
join person pr
    on pr.person_id = r.person_id
