{{ incremental_from_table(
    key='id',
    table='invoice_discounts',
    parents={
        'invoices': 'invoice_id',
        'encounters': 'invoices.encounter_id'
    }
) }}
{{ invoice_discounts_base(network=none) }}
