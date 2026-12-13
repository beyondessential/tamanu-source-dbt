-- int__vaccine_status_changes -- for each vaccination record, the change that put it in the status
-- it holds now: who made it, when, the status it left and the reason given.
--
-- Grain: one row per vaccination record that has such a change in the change history. A record
-- with no history, or whose history never reaches its current status, has no row. Not
-- partitioned by facility: a consumer attaches it to rows of a facility-scoped dataset by
-- vaccination_id.
--
-- See specs/reports/vaccine-audit-line-list.md for the BL clauses this model implements.

with history as (
    select
        id,
        changelog_id,
        logged_at,
        updated_at,
        updated_by_user_id,
        status,
        reason,
        -- BL-002: the status the record held before each entry, in the order the changes happened
        lag(status) over (
            partition by id
            order by logged_at, updated_at, changelog_id
        ) as previous_status
    from {{ ref('vaccine_administrations_change_logs') }}
),

-- BL-001: an entry that moved the record into the status it holds now. An edit that left the
-- status alone is not a transition.
entered_current_status as (
    select
        h.id,
        h.changelog_id,
        h.logged_at,
        h.updated_at,
        h.updated_by_user_id,
        h.reason,
        h.previous_status
    from history h
    join {{ ref('vaccine_administrations') }} va
        on va.id = h.id
        and va.status = h.status
    where h.previous_status is distinct from h.status
),

-- BL-001: the latest such entry, ordered as the history is ordered above
latest_transition as (
    select distinct on (id)
        id,
        logged_at,
        updated_by_user_id,
        reason,
        previous_status
    from entered_current_status
    order by id asc, logged_at desc, updated_at desc, changelog_id desc
)

select
    lt.id as vaccination_id,
    lt.logged_at as changed_at,
    u.display_name as changed_by,
    -- BL-004: the status the record left, in the dataset's wording. NULL when the record was
    -- created in its current status.
    case lt.previous_status
        when 'GIVEN' then 'Given'
        when 'NOT_GIVEN' then 'Not given'
        when 'RECORDED_IN_ERROR' then 'Recorded in error'
        when 'HISTORICAL' then 'Historical'
    end as previous_status,
    -- BL-004: the reason given for the change, NULL when blank
    nullif(lt.reason, '') as reason
from latest_transition lt
left join {{ ref('users') }} u on u.id = lt.updated_by_user_id
