{{ incremental_from_table(
    key='id',
    table='imaging_requests',
    parents={'encounters': 'encounter_id'}
) }}
{{ imaging_requests_base(network=none) }}
