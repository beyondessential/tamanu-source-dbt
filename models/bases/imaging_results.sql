{{ incremental_from_table(
    key='id',
    table='imaging_results',
    parents={
        'imaging_requests': 'imaging_request_id',
        'encounters': 'imaging_requests.encounter_id'
    }
) }}
select
    ires.id,
    ires.completed_at::timestamp as datetime,
    ires.description,
    ires.imaging_request_id,
    ires.external_code,
    ires.completed_by_id,
    ires.visibility_status,
    greatest(
        ires.updated_at_sync_tick,
        ireq.updated_at_sync_tick,
        e.updated_at_sync_tick
    ) as updated_at_sync_tick
from {{ source('tamanu', 'imaging_results') }} ires
join {{ source('tamanu', 'imaging_requests') }} ireq on ireq.id = ires.imaging_request_id
join {{ source('tamanu', 'encounters') }} e on e.id = ireq.encounter_id
where ires.deleted_at is null
    and ireq.deleted_at is null
    and e.deleted_at is null
    and e.patient_id != '{{ var("test_patient") }}'
    {%- if is_incremental() %}
    and (
        ires.updated_at_sync_tick >= {{ last_sync_tick() }}
        or ireq.updated_at_sync_tick >= {{ last_sync_tick() }}
        or e.updated_at_sync_tick >= {{ last_sync_tick() }}
    )
    {%- endif %}
