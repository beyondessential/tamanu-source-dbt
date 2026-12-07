{{ incremental_from_table(
    key='id',
    table='invoice_payments',
    parents={
        'invoices': 'invoice_id',
        'encounters': 'invoices.encounter_id'
    }
) }}
{{ invoice_payments_base(network=none) }}
