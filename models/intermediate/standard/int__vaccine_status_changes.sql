-- int__vaccine_status_changes -- one row per change of a vaccination record's status: who made it,
-- when, the status it left and the status it entered.
--
-- Grain: one row per change-history entry whose status differs from the entry before it,
-- including the entry that created the record. An edit that left the status alone gives no row.
-- Not partitioned by facility: a consumer attaches it to rows of a facility-scoped dataset by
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
        -- BL-002: the status the record held before each entry, in the order the changes happened
        lag(status) over (
            partition by id
            order by logged_at, updated_at, changelog_id
        ) as previous_status
    from {{ ref('vaccine_administrations_change_logs') }}
),

-- BL-001: an entry that put the record in a status other than the one before it. The first entry
-- is the creation and has no previous status.
status_changes as (
    select
        h.id,
        h.changelog_id,
        h.logged_at,
        h.updated_at,
        h.updated_by_user_id,
        h.status,
        h.previous_status
    from history h
    join {{ ref('vaccine_administrations') }} va
        on va.id = h.id
    where h.previous_status is distinct from h.status
)

select
    sc.id as vaccination_id,
    sc.changelog_id as change_id,
    -- BL-003: 1 for the record's first status change, in the order of BL-002
    row_number() over (
        partition by sc.id
        order by sc.logged_at, sc.updated_at, sc.changelog_id
    ) as change_number,
    sc.logged_at as changed_at,
    u.display_name as changed_by,
    -- BL-004: the statuses in the dataset's wording
    case sc.previous_status
        when 'GIVEN' then 'Given'
        when 'NOT_GIVEN' then 'Not given'
        when 'RECORDED_IN_ERROR' then 'Recorded in error'
        when 'HISTORICAL' then 'Historical'
    end as previous_status,
    case sc.status
        when 'GIVEN' then 'Given'
        when 'NOT_GIVEN' then 'Not given'
        when 'RECORDED_IN_ERROR' then 'Recorded in error'
        when 'HISTORICAL' then 'Historical'
    end as new_status
from status_changes sc
left join {{ ref('users') }} u on u.id = sc.updated_by_user_id
