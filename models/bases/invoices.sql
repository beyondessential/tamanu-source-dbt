{{ incremental_from_table(
    key='id',
    table='invoices',
    parents={'encounters': 'encounter_id'}
) }}
{{ invoices_base(network=none) }}
