{{ incremental_from_table(
    key='id',
    table='pharmacy_order_prescriptions',
    parents={
        'pharmacy_orders': 'pharmacy_order_id',
        'encounters': 'pharmacy_orders.encounter_id'
    }
) }}
{{ pharmacy_order_prescriptions_base(network=none) }}
