{{ incremental_from_table(
    key='id',
    table='invoices_invoice_insurance_plans',
    parents={
        'invoices': 'invoice_id',
        'encounters': 'invoices.encounter_id'
    }
) }}
{{ invoices_invoice_insurance_plans_base(network=none) }}
