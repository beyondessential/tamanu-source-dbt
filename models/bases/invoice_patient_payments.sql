{{ incremental_from_table(
    key='id',
    table='invoice_patient_payments',
    parents={
        'invoice_payments': 'invoice_payment_id',
        'invoices': 'invoice_payments.invoice_id',
        'encounters': 'invoices.encounter_id'
    }
) }}
{{ invoice_patient_payments_base(network=none) }}
