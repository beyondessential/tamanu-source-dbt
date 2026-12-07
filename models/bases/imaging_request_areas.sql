{{ incremental_from_table(
    key='id',
    table='imaging_request_areas',
    parents={
        'imaging_requests': 'imaging_request_id',
        'encounters': 'imaging_requests.encounter_id'
    }
) }}
select
    ira.id,
    ira.imaging_request_id,
    ira.area_id,
    greatest(
        ira.updated_at_sync_tick,
        ir.updated_at_sync_tick,
        e.updated_at_sync_tick
    ) as updated_at_sync_tick
from {{ source('tamanu', 'imaging_request_areas') }} ira
join {{ source('tamanu', 'imaging_requests') }} ir on ir.id = ira.imaging_request_id
join {{ source('tamanu', 'encounters') }} e on e.id = ir.encounter_id
where ira.deleted_at is null
    and ir.deleted_at is null
    and e.deleted_at is null
    and e.patient_id != '{{ var("test_patient") }}'
    {%- if is_incremental() %}
    and (
        ira.updated_at_sync_tick >= {{ last_sync_tick() }}
        or ir.updated_at_sync_tick >= {{ last_sync_tick() }}
        or e.updated_at_sync_tick >= {{ last_sync_tick() }}
    )
    {%- endif %}
