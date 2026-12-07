{{ incremental_from_table(
    key='id',
    table='procedures',
    parents={'encounters': 'encounter_id'}
) }}
{{ procedures_base(network=none) }}
