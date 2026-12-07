{{ incremental_from_table(
    key='id',
    table='encounter_diets',
    parents={'encounters': 'encounter_id'}
) }}
{{ encounter_diets_base(network=none) }}
