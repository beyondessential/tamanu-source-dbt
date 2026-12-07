{{ incremental_from_table(
    key='id',
    table='encounter_prescriptions',
    parents={'encounters': 'encounter_id'}
) }}
{{ encounter_prescriptions_base(network=none) }}
