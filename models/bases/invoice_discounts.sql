{{ incremental_from_table(
    key='id',
    table='invoice_discounts',
    parents={
        'invoices': 'invoice_id',
        'encounters': 'invoices.encounter_id'
    }
) }}
select
    id.id,
    id.invoice_id,
    id.percentage,
    id.reason,
    id.is_manual,
    id.applied_by_user_id,
    id.applied_time,
    greatest(
        id.updated_at_sync_tick,
        i.updated_at_sync_tick,
        e.updated_at_sync_tick
    ) as updated_at_sync_tick
from {{ source('tamanu', 'invoice_discounts') }} id
join {{ source('tamanu', 'invoices') }} i on i.id = id.invoice_id
join {{ source('tamanu', 'encounters') }} e on e.id = i.encounter_id
where
    id.deleted_at is null
    and i.deleted_at is null
    and e.deleted_at is null
    and e.patient_id != '{{ var("test_patient") }}'
    {%- if is_incremental() %}
    and (
        id.updated_at_sync_tick >= {{ last_sync_tick() }}
        or i.updated_at_sync_tick >= {{ last_sync_tick() }}
        or e.updated_at_sync_tick >= {{ last_sync_tick() }}
    )
    {%- endif %}
