{{ incremental_from_table(
    key='id',
    table='invoice_item_finalised_insurances',
    parents={
        'invoice_items': 'invoice_item_id',
        'invoices': 'invoice_items.invoice_id',
        'encounters': 'invoices.encounter_id'
    }
) }}
select
    iifi.id,
    iifi.invoice_item_id,
    iifi.invoice_insurance_plan_id,
    iifi.coverage_value_final,
    greatest(
        iifi.updated_at_sync_tick,
        ii.updated_at_sync_tick,
        i.updated_at_sync_tick,
        e.updated_at_sync_tick
    ) as updated_at_sync_tick
from {{ source('tamanu', 'invoice_item_finalised_insurances') }} iifi
join {{ source('tamanu', 'invoice_items') }} ii on ii.id = iifi.invoice_item_id
join {{ source('tamanu', 'invoices') }} i on i.id = ii.invoice_id
join {{ source('tamanu', 'encounters') }} e on e.id = i.encounter_id
where
    iifi.deleted_at is null
    and ii.deleted_at is null
    and i.deleted_at is null
    and e.deleted_at is null
    and e.patient_id != '{{ var("test_patient") }}'
    {%- if is_incremental() %}
    and (
        iifi.updated_at_sync_tick >= {{ last_sync_tick() }}
        or ii.updated_at_sync_tick >= {{ last_sync_tick() }}
        or i.updated_at_sync_tick >= {{ last_sync_tick() }}
        or e.updated_at_sync_tick >= {{ last_sync_tick() }}
    )
    {%- endif %}
