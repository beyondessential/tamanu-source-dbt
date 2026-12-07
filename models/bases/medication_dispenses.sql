{{ incremental_from_table(
    key='id',
    table='medication_dispenses',
    parents={
        'pharmacy_order_prescriptions': 'pharmacy_order_prescription_id',
        'pharmacy_orders': 'pharmacy_order_prescriptions.pharmacy_order_id',
        'encounters': 'pharmacy_orders.encounter_id'
    }
) }}
{{ medication_dispenses_base(network=none) }}
