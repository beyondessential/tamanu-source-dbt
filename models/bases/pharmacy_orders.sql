{{ incremental_from_table(
    key='id',
    table='pharmacy_orders',
    parents={'encounters': 'encounter_id'}
) }}
{{ pharmacy_orders_base(network=none) }}
