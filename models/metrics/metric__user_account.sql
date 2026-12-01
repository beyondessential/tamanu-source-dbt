-- metric__user_account -- D5 metric view for the user account indicator registered in
-- documentations/metrics/user.yml: user_account.
--
-- Tamanu user accounts, one row per user, dated to the day the account was created. No facility
-- or sex: a user can access several facilities and has no recorded sex.
--
-- The registry carries the definition; this model is its implementation.
-- See specs/dbt-model/metric__user_account.md for BL-001..BL-005.

with users as (
    select * from {{ ref('users') }}
)

-- D5 wide format: value_boolean is unused by this metric
select
    'user_account'::text as metric_id,
    null::text as variant_id,
    u.id::varchar as subject_id,
    -- BL-002: the user record's own creation time, already deployment-local in the base
    u.created_datetime::date as period_start,
    null::date as period_end,
    'day'::text as period_granularity,
    1::numeric as value_numeric,
    null::boolean as value_boolean,
    -- BL-004
    u.role as role_id,
    u.visibility_status
from users u
-- BL-001: every user but the system user
where u.id <> '00000000-0000-0000-0000-000000000000'
