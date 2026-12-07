{{ incremental_from_table(
    key='id',
    table='contributing_death_causes',
    parents={'patient_death_data': 'patient_death_data_id'}
) }}
select
    cdc.id,
    cdc.time_after_onset as mins_after_onset,
    cdc.patient_death_data_id,
    cdc.condition_id,
    greatest(cdc.updated_at_sync_tick, pdd.updated_at_sync_tick) as updated_at_sync_tick
from {{ source('tamanu', 'contributing_death_causes') }} cdc
join {{ source('tamanu', 'patient_death_data') }} pdd on pdd.id = cdc.patient_death_data_id
where cdc.deleted_at is null
    and pdd.deleted_at is null
    and pdd.patient_id != '{{ var("test_patient") }}'
    {%- if is_incremental() %}
    and (
        cdc.updated_at_sync_tick >= {{ last_sync_tick() }}
        or pdd.updated_at_sync_tick >= {{ last_sync_tick() }}
    )
    {%- endif %}
