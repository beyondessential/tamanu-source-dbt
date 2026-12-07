{{ incremental_from_table(
    key='id',
    table='invoice_item_discounts',
    parents={
        'invoice_items': 'invoice_item_id',
        'invoices': 'invoice_items.invoice_id',
        'encounters': 'invoices.encounter_id'
    }
) }}
select
    iid.id,
    iid.invoice_item_id,
    iid.amount,
    iid.type,
    iid.reason,
    greatest(
        iid.updated_at_sync_tick,
        ii.updated_at_sync_tick,
        i.updated_at_sync_tick,
        e.updated_at_sync_tick
    ) as updated_at_sync_tick
from {{ source('tamanu', 'invoice_item_discounts') }} iid
join {{ source('tamanu', 'invoice_items') }} ii on ii.id = iid.invoice_item_id
join {{ source('tamanu', 'invoices') }} i on i.id = ii.invoice_id
join {{ source('tamanu', 'encounters') }} e on e.id = i.encounter_id
where
    iid.deleted_at is null
    and ii.deleted_at is null
    and i.deleted_at is null
    and e.deleted_at is null
    and e.patient_id != '{{ var("test_patient") }}'
    {%- if is_incremental() %}
    and (
        iid.updated_at_sync_tick >= {{ last_sync_tick() }}
        or ii.updated_at_sync_tick >= {{ last_sync_tick() }}
        or i.updated_at_sync_tick >= {{ last_sync_tick() }}
        or e.updated_at_sync_tick >= {{ last_sync_tick() }}
    )
    {%- endif %}
