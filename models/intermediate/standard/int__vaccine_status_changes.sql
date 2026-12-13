{%- set network = none -%}
-- int__vaccine_status_changes -- one row per change of a vaccination record's status: who made it,
-- when, the status it left and the status it entered.
--
-- Grain: one row per change-history entry whose status differs from the entry before it, for the
-- vaccination records of one partition. A record's creation entry and an edit that left the status
-- alone give no row.
--
-- See specs/reports/vaccine-audit-line-list.md for the BL clauses this model implements.

with history as (
    select
        id,
        changelog_id,
        logged_at,
        updated_by_user_id,
        status,
        -- BL-005: the status the record held before each entry, in the order the changes happened
        lag(status) over (
            partition by id
            order by logged_at_utc, record_updated_at_utc, changelog_id
        ) as previous_status,
        logged_at_utc,
        record_updated_at_utc
    from {{ partition_ref('vaccine_administrations_change_logs', network) }}
),

-- BL-004: an entry that moved the record from one status to another. The first entry is the
-- creation and has no previous status.
status_changes as (
    select
        h.id,
        h.changelog_id,
        h.logged_at,
        h.updated_by_user_id,
        h.status,
        h.previous_status,
        h.logged_at_utc,
        h.record_updated_at_utc
    from history h
    join {{ partition_ref('vaccine_administrations', network) }} va
        on va.id = h.id
    where h.previous_status is not null
        and h.previous_status is distinct from h.status
)

select
    sc.id as vaccination_id,
    sc.changelog_id as change_id,
    -- BL-006: 1 for the record's first status change, in the order of BL-005
    row_number() over (
        partition by sc.id
        order by sc.logged_at_utc, sc.record_updated_at_utc, sc.changelog_id
    ) as change_number,
    sc.logged_at as changed_at,
    u.display_name as changed_by,
    -- BL-007: the statuses in the dataset's wording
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
