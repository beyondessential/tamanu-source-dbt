{{ incremental_from_logs(
    key='imaging_request_id',
    table='imaging_requests'
) }}
-- Thin projection of the imaging request change log -- source filters, no window functions, so
-- consumers can filter it and have the predicate reach the (table_name, record_id) index.
-- logged_at is when the change happened, authored once on the server it happened on and copied
-- verbatim; the request's own created_at and updated_at are not synced, so on central they are
-- the time the row arrived (specs/dbt-model/metric__imaging_request.md BL-017).
-- logged_at and record_updated_at are in the deployment's local time, as in the lab request,
-- discharge and registration change-log bases (MAUI-6960).
select
    c.id as changelog_id,
    c.record_id as imaging_request_id,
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
join {{ source('tamanu', 'imaging_requests') }} ir
    on ir.id = c.record_id
    and ir.deleted_at is null
join {{ source('tamanu', 'encounters') }} e
    on e.id = ir.encounter_id
    and e.deleted_at is null
    and e.patient_id != '{{ var("test_patient") }}'
where
    c.table_name = 'imaging_requests'
    and c.record_deleted_at is null
{%- if is_incremental() %}
    and c.record_id in ({{ changed_since_last_run('imaging_requests') }})
    {%- endif %}
