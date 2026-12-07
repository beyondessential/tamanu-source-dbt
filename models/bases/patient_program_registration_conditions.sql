{{ incremental_from_table(
    key='id',
    table='patient_program_registration_conditions',
    parents={'patient_program_registrations': 'patient_program_registration_id'}
) }}
{{ patient_program_registration_conditions_base(network=none) }}
