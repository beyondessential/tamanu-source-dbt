{{ incremental_from_table(
    key='id',
    table='invoice_item_discounts',
    parents={
        'invoice_items': 'invoice_item_id',
        'invoices': 'invoice_items.invoice_id',
        'encounters': 'invoices.encounter_id'
    }
) }}
{{ invoice_item_discounts_base(network=none) }}
