{% macro vaccine_status_changes_core(network=none, vaccination_filter=none) %}
-- One row per change of a vaccination record's status: who made it, when, the status it left and
-- the status it entered. Grain: one row per change-history entry whose status differs from the
-- entry before it, for the vaccination records of one partition, including the entry that
-- created the record. An edit that left the status alone gives no row.
--
-- vaccination_filter is SQL text on the alias `va`, the vaccine_administrations base row. It
-- selects which vaccination records are read and is applied before the lag window, so only the
-- selected records' change histories are scanned. It is row-selecting: every history entry of a
-- selected record is read, so a record's previous status never depends on the filter. A caller
-- re-applies the same predicate on its own output, so correctness never depends on this filter.
--
-- See specs/reports/vaccine-audit-line-list.md for the BL clauses this macro implements.

with history as (
{%- if vaccination_filter %}
    -- BL-009: each selected vaccination's history is read through its own id, so only the
    -- selected records' change-log rows are touched
    select
        l.id,
        l.changelog_id,
        l.logged_at,
        l.updated_by_user_id,
        l.status,
        l.logged_at_utc,
        l.record_updated_at_utc,
        l.previous_status
    from {{ partition_ref('vaccine_administrations', network) }} va
    cross join lateral (
        select
            h.id,
            h.changelog_id,
            h.logged_at,
            h.updated_by_user_id,
            h.status,
            h.logged_at_utc,
            h.record_updated_at_utc,
            -- BL-005: the status the record held before each entry, in the order the changes happened
            lag(h.status) over (order by h.logged_at_utc, h.record_updated_at_utc, h.changelog_id) as previous_status
        from {{ partition_ref('vaccine_administrations_change_logs', network) }} h
        where h.id = va.id
    ) l
    where {{ vaccination_filter }}
{%- else %}
    select
        h.id,
        h.changelog_id,
        h.logged_at,
        h.updated_by_user_id,
        h.status,
        -- BL-005: the status the record held before each entry, in the order the changes happened
        lag(h.status) over (
            partition by h.id
            order by h.logged_at_utc, h.record_updated_at_utc, h.changelog_id
        ) as previous_status,
        h.logged_at_utc,
        h.record_updated_at_utc
    from {{ partition_ref('vaccine_administrations_change_logs', network) }} h
    join {{ partition_ref('vaccine_administrations', network) }} va
        on va.id = h.id
{%- endif %}
),

-- BL-004: an entry that put the record in a status other than the one before it. The first entry
-- is the creation and has no previous status.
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
    where h.previous_status is distinct from h.status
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

{% endmacro %}
