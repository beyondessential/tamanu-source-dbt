{{ incremental_from_table(
    key='id',
    table='appointments',
    parents={'appointment_schedules': 'schedule_id'}
) }}
{{ outpatient_appointments_base(network=none) }}
