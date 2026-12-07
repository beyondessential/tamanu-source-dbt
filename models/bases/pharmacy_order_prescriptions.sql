{{ incremental_from_table(
    key='id',
    table='pharmacy_order_prescriptions',
    parents={
        'pharmacy_orders': 'pharmacy_order_id',
        'encounters': 'pharmacy_orders.encounter_id'
    }
) }}
select
    pop.id,
    pop.pharmacy_order_id,
    pop.prescription_id,
    pop.ongoing_prescription_id,
    pop.display_id,
    pop.quantity,
    pop.repeats,
    pop.is_completed,
    greatest(
        pop.updated_at_sync_tick,
        po.updated_at_sync_tick,
        e.updated_at_sync_tick
    ) as updated_at_sync_tick
from {{ source('tamanu', 'pharmacy_order_prescriptions') }} pop
join {{ source('tamanu', 'pharmacy_orders') }} po on po.id = pop.pharmacy_order_id
join {{ source('tamanu', 'encounters') }} e on e.id = po.encounter_id
where pop.deleted_at is null
    and po.deleted_at is null
    and e.deleted_at is null
    and e.patient_id != '{{ var("test_patient") }}'
    {%- if is_incremental() %}
    and (
        pop.updated_at_sync_tick >= {{ last_sync_tick() }}
        or po.updated_at_sync_tick >= {{ last_sync_tick() }}
        or e.updated_at_sync_tick >= {{ last_sync_tick() }}
    )
    {%- endif %}
