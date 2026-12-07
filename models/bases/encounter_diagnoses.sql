{{ incremental_from_table(
    key='id',
    table='encounter_diagnoses',
    parents={'encounters': 'encounter_id'}
) }}
{{ encounter_diagnoses_base(network=none) }}
