{{ incremental_from_table(
    key='id',
    table='imaging_requests',
    parents={'encounters': 'encounter_id'}
) }}
select
    ir.id,
    ir.display_id,
    ir.requested_date::timestamp as datetime,
    ir.status,
    ir.priority,
    ir.imaging_type,
    ir.encounter_id,
    ir.requested_by_id,
    ir.completed_by_id,
    ir.location_id,
    ir.location_group_id,
    ir.reason_for_cancellation,
    greatest(ir.updated_at_sync_tick, e.updated_at_sync_tick) as updated_at_sync_tick
from {{ source('tamanu', 'imaging_requests') }} ir
join {{ source('tamanu', 'encounters') }} e on e.id = ir.encounter_id
where ir.deleted_at is null
    and e.deleted_at is null
    and e.patient_id != '{{ var("test_patient") }}'
    {%- if is_incremental() %}
    and (
        ir.updated_at_sync_tick >= {{ last_sync_tick() }}
        or e.updated_at_sync_tick >= {{ last_sync_tick() }}
    )
    {%- endif %}
