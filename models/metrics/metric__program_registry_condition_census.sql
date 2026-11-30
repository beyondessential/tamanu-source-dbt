{%- set network = none -%}
-- See specs/dbt-model/metric__program_registry_condition_census.md for the BL clauses this module implements.
-- metric__program_registry_condition_census -- D5 metric view for the program registry
-- condition census indicator registered in documentations/metrics/program_registry.yml:
-- program_registry_condition_census.
-- Spec: specs/dbt-model/metric__program_registry_condition_census.md (BL-001..BL-009).
--
-- Point-in-time grain: one row per registry condition per complete month in which the condition
-- was held at the month end by a patient who was on the registry at that month end. Summing
-- value_numeric within one registry_code, month and condition_code is how many patients on the
-- registry carried that condition -- ARF vs RHD, mild vs severe, type 1 vs type 2 diabetes --
-- without a registry-specific model to pivot them into columns.

with census as (
    select * from {{ partition_ref('metric__program_registry_census', network) }}
),

registration_conditions as (
    select * from {{ partition_ref('patient_program_registration_conditions', network) }}
),

condition_change_logs as (
    select * from {{ partition_ref('patient_program_registration_conditions_change_logs', network) }}
),

registry_conditions as (
    select * from {{ ref('program_registry_conditions') }}
),

condition_categories as (
    select * from {{ ref('program_registry_condition_categories') }}
),

-- BL-002: the population is the census -- enrolments active at the month end -- read from the
-- census metric itself, so the two cannot disagree about who was on the registry
active_months as (
    select
        c.*,
        (c.period_end + interval '1 day')::timestamp as next_month_start
    from census c
),

-- BL-003: a condition is held at a month end when it was recorded before the next month began
-- and not deleted by then. Deletion is one-way, so the current row's deletion date is enough
held as (
    select
        am.*,
        rc.id as registration_condition_id,
        rc.program_registry_condition_id,
        rc.program_registry_condition_category_id as current_category_id
    from active_months am
    join registration_conditions rc
        on rc.patient_program_registration_id = am.subject_id
        and rc.datetime < am.next_month_start
        and (rc.deleted_datetime is null or rc.deleted_datetime >= am.next_month_start)
),

-- BL-004: the category as at the month end, from the condition's change log -- a condition
-- confirmed in May and resolved in September is held, and confirmed, in June. With no logged
-- change by then, the earliest logged category is carried back; with no log at all (changed only
-- before Tamanu 2.33.0) the current category is used
-- One pick per condition and month over an equi-join, rather than a lookup per row: the change
-- log is an inlined CTE with no index, so a per-row lookup rescans it for every month.
category_as_at as (
    select distinct on (h.registration_condition_id, h.period_start)
        h.registration_condition_id,
        h.period_start,
        cl.program_registry_condition_category_id as category_id
    from held h
    inner join condition_change_logs cl
        on
            h.registration_condition_id = cl.id
            and cl.logged_at < h.next_month_start
    order by h.registration_condition_id asc, h.period_start asc, cl.logged_at_utc desc
),

category_first_logged as (
    select distinct on (cl.id)
        cl.id as registration_condition_id,
        cl.program_registry_condition_category_id as category_id
    from condition_change_logs cl
    order by cl.id asc, cl.logged_at_utc asc
),

categorised as (
    select
        h.*,
        coalesce(as_at.category_id, first_logged.category_id, h.current_category_id) as category_id,
        case
            when as_at.category_id is not null then 'change log'
            when first_logged.category_id is not null then 'carried back'
            else 'current state'
        end as category_basis
    from held h
    left join category_as_at as_at
        on
            h.registration_condition_id = as_at.registration_condition_id
            and h.period_start = as_at.period_start
    left join category_first_logged first_logged
        on h.registration_condition_id = first_logged.registration_condition_id
)

select
    'program_registry_condition_census'::text as metric_id,
    null::text as variant_id,
    c.registration_condition_id::varchar as subject_id,
    c.period_start,
    c.period_end,
    'month'::text as period_granularity,
    -- BL-001: one condition held at the month end per row
    1::numeric as value_numeric,
    null::boolean as value_boolean,

    -- BL-006: the enrolment, so a consumer can count distinct patients across conditions
    c.subject_id as episode_id,
    c.registry_code,
    c.registry_name,

    -- BL-005: the registry's own condition list, as a disaggregation
    rcd.code as condition_code,
    rcd.name as condition,
    cat.code as condition_category_code,
    cat.name as condition_category,
    c.category_basis,

    -- BL-008: demographics and location are the census row's, so the two always match
    c.currently_at_type,
    c.currently_at_id,
    c.facility_id,
    c.sex,
    c.age_years

from categorised c
-- BL-005: a condition's definition is required to say what it is
join registry_conditions rcd on rcd.id = c.program_registry_condition_id
left join condition_categories cat on cat.id = c.category_id
-- BL-007: a condition that was disproven, resolved or recorded in error by the month end is not
-- held at it. These are Tamanu's fixed category codes (constants/programRegistry.ts); a
-- registry's own categories -- confirmed, suspected -- are kept and carried as a disaggregation
where cat.code is null
    or cat.code not in ('disproven', 'resolved', 'recordedInError')
