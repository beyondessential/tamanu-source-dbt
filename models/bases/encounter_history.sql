{{ incremental_from_table(
    key='id',
    table='encounter_history',
    parents={'encounters': 'encounter_id'}
) }}
{{ encounter_history_base(network=none) }}
