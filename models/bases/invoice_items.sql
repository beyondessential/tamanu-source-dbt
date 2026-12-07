{{ incremental_from_table(
    key='id',
    table='invoice_items',
    indexes=[['invoice_id'], ['source_record_type', 'source_record_id']],
    parents={
        'invoices': 'invoice_id',
        'encounters': 'invoices.encounter_id'
    }
) }}
select
    ii.id,
    ii.invoice_id,
    ii.order_date::date as date,
    ii.product_id,
    ii.product_code_final,
    ii.product_name_final,
    ii.price_final,
    ii.is_fixed_price_final,
    ii.manual_entry_price,
    ii.quantity,
    ii.ordered_by_user_id,
    ii.approved,
    ii.source_record_type,
    ii.source_record_id,
    greatest(
        ii.updated_at_sync_tick,
        i.updated_at_sync_tick,
        e.updated_at_sync_tick
    ) as updated_at_sync_tick
from {{ source('tamanu', 'invoice_items') }} ii
join {{ source('tamanu', 'invoices') }} i on i.id = ii.invoice_id
join {{ source('tamanu', 'encounters') }} e on e.id = i.encounter_id
where
    ii.deleted_at is null
    and i.deleted_at is null
    and e.deleted_at is null
    and e.patient_id != '{{ var("test_patient") }}'
    {%- if is_incremental() %}
    and (
        ii.updated_at_sync_tick >= {{ last_sync_tick() }}
        or i.updated_at_sync_tick >= {{ last_sync_tick() }}
        or e.updated_at_sync_tick >= {{ last_sync_tick() }}
    )
    {%- endif %}
