-- metric__program_registry_status_change -- D5 metric view for the program registry status
-- change indicator registered in documentations/metrics/program_registry.yml:
-- program_registry_status_change.
--
-- Changes of clinical status on a patient's program registration, one row per change-log version
-- that changes the status, dated to the day it was logged.
--
-- The registry carries the definition; this model is its implementation.
-- See specs/dbt-model/metric__program_registry_status_change.md for BL-001..BL-005.

with change_logs as (
    select * from {{ ref('patient_program_registrations_change_logs') }}
),

registrations as (
    select * from {{ ref('patient_program_registrations') }}
),

registries as (
    select * from {{ ref('program_registries') }}
),

person as (
    select * from {{ ref('clinical__person') }}
),

-- BL-001: each version beside the previous version's status, ordered in UTC because local time
-- repeats an hour at a daylight-saving change. Versions of deleted registrations or registries
-- are excluded; recordedInError versions are kept.
versions as (
    select
        cl.changelog_id,
        cl.patient_id,
        cl.program_registry_id,
        cl.facility_id,
        cl.logged_at,
        cl.clinical_status_id,
        lag(cl.clinical_status_id) over (
            partition by cl.id
            order by cl.logged_at_utc, cl.record_updated_at_utc, cl.changelog_id
        ) as previous_clinical_status_id,
        row_number() over (
            partition by cl.id
            order by cl.logged_at_utc, cl.record_updated_at_utc, cl.changelog_id
        ) as version_number
    from change_logs cl
    join registrations ppr
        on ppr.id = cl.id
    join registries r
        on r.id = cl.program_registry_id
),

-- BL-001: a version counts when its status differs from the previous version's; the first
-- version counts only when it carries a status
status_changes as (
    select *
    from versions
    where (version_number = 1 and clinical_status_id is not null)
        or (version_number > 1 and clinical_status_id is distinct from previous_clinical_status_id)
)

-- D5 wide format: value_boolean is unused by this metric
select
    'program_registry_status_change'::text as metric_id,
    null::text as variant_id,
    sc.changelog_id::varchar as subject_id,
    -- BL-002: logged_at is already deployment-local in the base
    sc.logged_at::date as period_start,
    null::date as period_end,
    'day'::text as period_granularity,
    1::numeric as value_numeric,
    null::boolean as value_boolean,
    sc.program_registry_id,
    -- BL-003: NULL for a registration followed at a village
    sc.facility_id,
    -- BL-004
    pr.gender_source_value as sex,
    -- BL-004: age in whole years at period_start; the NULL rule lives in the macro
    {{ age_years('sc.logged_at::date', 'pr') }} as age_years
from status_changes sc
join person pr
    on pr.person_id = sc.patient_id
