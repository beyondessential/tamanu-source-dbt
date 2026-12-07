{{ incremental_from_table(
    key='id',
    table='appointments',
    parents={'appointment_schedules': 'schedule_id'}
) }}
select
    a.id,
    a.created_at at time zone '{{ var("timezone") }}' as created_datetime,
    a.start_time::timestamp as start_datetime,
    a.end_time::timestamp as end_datetime,
    a.patient_id,
    a.clinician_id,
    a.encounter_id,
    a.schedule_id,
    a.location_group_id,
    a.appointment_type_id,
    case
        when a.is_high_priority then 'Yes' else 'No'
    end as priority,
    a.status,
    s.until_date::date as until_date,
    s.interval,
    s.days_of_week,
    s.frequency,
    s.nth_weekday,
    s.occurrence_count,
    s.is_fully_generated,
    s.generated_until_date,
    s.cancelled_at_date,
    greatest(a.updated_at_sync_tick, s.updated_at_sync_tick) as updated_at_sync_tick
from {{ source('tamanu', 'appointments') }} a
left join {{ source('tamanu', 'appointment_schedules') }} s on s.id = a.schedule_id
where a.deleted_at is null
    and a.patient_id != '{{ var("test_patient") }}'
    and a.appointment_type_id notnull
    {%- if is_incremental() %}
    and (
        a.updated_at_sync_tick >= {{ last_sync_tick() }}
        or s.updated_at_sync_tick >= {{ last_sync_tick() }}
    )
    {%- endif %}
