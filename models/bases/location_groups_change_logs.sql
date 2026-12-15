{{ incremental_from_logs(
    key='location_group_id',
    table='location_groups'
) }}
-- Thin projection of the location group change log -- source filters, no window functions, so
-- consumers can filter it and have the predicate reach the (table_name, record_id) index.
-- logged_at is when the change happened, authored once on the server it happened on and copied
-- verbatim, so it dates a change of visibility_status (specs/dbt-model/
-- metric__inpatient_census.md BL-013).
-- logged_at and record_updated_at are in the deployment's local time, as in every other
-- change-log base (MAUI-6960).
select
    c.id as changelog_id,
    c.record_id as location_group_id,
    c.logged_at at time zone '{{ var("timezone") }}' as logged_at,
    c.record_updated_at at time zone '{{ var("timezone") }}' as record_updated_at,
    -- sort-only: local logged_at and record_updated_at repeat an hour at a DST fall-back, so
    -- order history by these
    c.logged_at at time zone 'UTC' as logged_at_utc,
    c.record_updated_at at time zone 'UTC' as record_updated_at_utc,
    c.updated_by_user_id,
    c.updated_at_sync_tick,
    c.record_data
from {{ source('logs__tamanu', 'changes') }} c
join {{ source('tamanu', 'location_groups') }} r
    on r.id = c.record_id
    and r.deleted_at is null
where
    c.table_name = 'location_groups'
    and c.record_deleted_at is null
{%- if is_incremental() %}
    and c.record_id in ({{ changed_since_last_run('location_groups') }})
    {%- endif %}
