-- Singular tests for ds__ehr_use_monthly. One row per violation, tagged with the acceptance
-- criterion it breaks. See specs/dbt-model/ds__ehr_use_monthly.md.

with ehr_use as (
    select * from {{ ref('ds__ehr_use_monthly') }}
),

-- AC-003: the running total never decreases from one month to the next for a combination
previous_totals as (
    select
        measure,
        facility_id,
        sex,
        period_start,
        cumulative_value,
        lag(cumulative_value) over (
            partition by measure, facility_id, sex
            order by period_start
        ) as previous_cumulative_value
    from ehr_use
)

select
    'AC-003' as failed_ac,
    measure,
    facility_id,
    sex,
    period_start
from previous_totals
where cumulative_value < previous_cumulative_value
