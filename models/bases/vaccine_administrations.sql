{{ incremental_from_table(
    key='id',
    table='administered_vaccines',
    parents={'encounters': 'encounter_id'}
) }}
{{ vaccine_administrations_base(network=none) }}
