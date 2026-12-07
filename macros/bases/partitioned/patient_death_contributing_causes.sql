{#- Body of `patient_death_contributing_causes` and of its copy for each sensitive network. See
    specs/dbt-model/sensitive-facility-partition.md for the BL clauses. -#}
{%- macro patient_death_contributing_causes_base(network=none) -%}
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
    -- BL-005: the row follows its death record's partition
    and {{ facility_id_in_partition('pdd.facility_id', network) }}
{%- if is_incremental() %}
    and (
        cdc.updated_at_sync_tick >= {{ last_sync_tick() }}
        or pdd.updated_at_sync_tick >= {{ last_sync_tick() }}
    )
    {%- endif %}
{%- endmacro %}
