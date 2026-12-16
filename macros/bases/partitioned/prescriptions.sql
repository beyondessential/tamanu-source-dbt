{#- Body of `prescriptions` and of its copy for each sensitive network. See
    specs/dbt-model/sensitive-facility-partition.md for the BL clauses. -#}
{%- macro prescriptions_base(network=none) -%}
{#- BL-013 (see specs/dbt-model/ds__prescription_administrations.md): a prescription is kept
    through a live encounter prescription on a live encounter of a patient other than the test
    patient, or through a patient ongoing prescription of a live patient other than the test
    patient -- the one an ongoing medication added from the patient's record, or carried past
    its originating encounter, has. -#}
{%- set select_prescriptions -%}
select
    p.id,
    p.date::timestamp as datetime,
    p.start_date::timestamp as start_datetime,
    p.end_date::timestamp as end_datetime,
    p.medication_id,
    p.prescriber_id,
    p.indication,
    p.notes,
    p.route,
    p.quantity,
    p.repeats,
    p.is_ongoing,
    p.is_prn,
    p.is_variable_dose,
    p.dose_amount,
    p.dosing_unit,
    p.dispensing_unit,
    p.unit_conversion,
    p.frequency,
    p.duration_value,
    p.duration_unit,
    p.is_phone_order,
    p.ideal_times,
    p.discontinued as is_discontinued,
    p.discontinuing_clinician_id as discontinued_by_id,
    p.discontinuing_reason,
    p.discontinued_date::timestamp as discontinued_datetime,
    p.updated_at_sync_tick
from {{ source('tamanu', 'prescriptions') }} p
{%- endset -%}
{%- set has_encounter_link -%}
exists (
        select 1
        from {{ source('tamanu', 'encounter_prescriptions') }} ep
        join {{ source('tamanu', 'encounters') }} e on e.id = ep.encounter_id
        where ep.prescription_id = p.id
            and ep.deleted_at is null
            and e.deleted_at is null
            and e.patient_id != '{{ var("test_patient") }}'
    )
{%- endset -%}
{%- set has_ongoing_link -%}
exists (
        select 1
        from {{ source('tamanu', 'patient_ongoing_prescriptions') }} pop
        join {{ source('tamanu', 'patients') }} pt on pt.id = pop.patient_id
        where pop.prescription_id = p.id
            and pop.deleted_at is null
            and pt.deleted_at is null
            and pop.patient_id != '{{ var("test_patient") }}'
    )
{%- endset -%}
{%- set shared_filters -%}
    -- BL-006: the prescription follows the encounter it is prescribed in
    and {{ prescription_id_in_partition('p.id', network) }}
{%- if is_incremental() %}
    -- the prescription changed, or one of its links to a patient did
    and p.id in (
        select p2.id
        from {{ source('tamanu', 'prescriptions') }} p2
        where p2.updated_at_sync_tick >= {{ last_sync_tick() }}
        union
        select ep.prescription_id
        from {{ source('tamanu', 'encounter_prescriptions') }} ep
        join {{ source('tamanu', 'encounters') }} e on e.id = ep.encounter_id
        where ep.updated_at_sync_tick >= {{ last_sync_tick() }}
            or e.updated_at_sync_tick >= {{ last_sync_tick() }}
        union
        select pop.prescription_id
        from {{ source('tamanu', 'patient_ongoing_prescriptions') }} pop
        join {{ source('tamanu', 'patients') }} pt on pt.id = pop.patient_id
        where pop.updated_at_sync_tick >= {{ last_sync_tick() }}
            or pt.updated_at_sync_tick >= {{ last_sync_tick() }}
    )
    {%- endif %}
{%- endset -%}
-- BL-014 (see specs/dbt-model/ds__prescription_administrations.md): two disjoint branches, the
-- prescriptions with an encounter link and those with only an ongoing link
{{ select_prescriptions }}
where p.deleted_at is null
    and {{ has_encounter_link }}
    {{ shared_filters }}
union all
{{ select_prescriptions }}
where p.deleted_at is null
    and not {{ has_encounter_link }}
    and {{ has_ongoing_link }}
    {{ shared_filters }}
{%- endmacro %}
