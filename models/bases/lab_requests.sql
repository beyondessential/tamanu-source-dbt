{{ incremental_from_table(
    key='id',
    table='lab_requests',
    parents={'encounters': 'encounter_id'}
) }}
{{ lab_requests_base(network=none) }}
