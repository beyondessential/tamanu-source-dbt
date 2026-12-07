{{ incremental_from_table(
    key='id',
    table='invoice_patient_payments',
    parents={
        'invoice_payments': 'invoice_payment_id',
        'invoices': 'invoice_payments.invoice_id',
        'encounters': 'invoices.encounter_id'
    }
) }}
select
    ipp.id,
    ipp.invoice_payment_id,
    ipp.method_id,
    ipp.cheque_number,
    greatest(
        ipp.updated_at_sync_tick,
        ipay.updated_at_sync_tick,
        i.updated_at_sync_tick,
        e.updated_at_sync_tick
    ) as updated_at_sync_tick
from {{ source('tamanu', 'invoice_patient_payments') }} ipp
join {{ source('tamanu', 'invoice_payments') }} ipay on ipay.id = ipp.invoice_payment_id
join {{ source('tamanu', 'invoices') }} i on i.id = ipay.invoice_id
join {{ source('tamanu', 'encounters') }} e on e.id = i.encounter_id
where
    ipp.deleted_at is null
    and ipay.deleted_at is null
    and i.deleted_at is null
    and e.deleted_at is null
    and e.patient_id != '{{ var("test_patient") }}'
    {%- if is_incremental() %}
    and (
        ipp.updated_at_sync_tick >= {{ last_sync_tick() }}
        or ipay.updated_at_sync_tick >= {{ last_sync_tick() }}
        or i.updated_at_sync_tick >= {{ last_sync_tick() }}
        or e.updated_at_sync_tick >= {{ last_sync_tick() }}
    )
    {%- endif %}
