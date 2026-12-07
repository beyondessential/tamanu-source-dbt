{{ incremental_from_table(
    key='encounter_id',
    table='discharges',
    parents={'encounters': 'encounter_id'}
) }}
{{ discharges_base(network=none) }}
