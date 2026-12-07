{{ incremental_from_table(
    key='id',
    table='contributing_death_causes',
    parents={'patient_death_data': 'patient_death_data_id'}
) }}
{{ patient_death_contributing_causes_base(network=none) }}
