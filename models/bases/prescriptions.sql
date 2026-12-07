{{ incremental_from_table(
    key='id',
    table='prescriptions',
    parents={
        'encounter_prescriptions.prescription_id': 'id',
        'encounters': 'encounter_prescriptions.encounter_id',
        'patient_ongoing_prescriptions.prescription_id': 'id',
        'patients': 'patient_ongoing_prescriptions.patient_id'
    }
) }}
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
-- a prescription belongs to a live patient other than the test patient through an encounter
-- prescription or through a patient ongoing prescription -- the one an ongoing medication added
-- from the patient's record, or carried past its originating encounter, has
where p.deleted_at is null
    and (
        exists (
            select 1
            from {{ source('tamanu', 'encounter_prescriptions') }} ep
            join {{ source('tamanu', 'encounters') }} e on e.id = ep.encounter_id
            where ep.prescription_id = p.id
                and ep.deleted_at is null
                and e.deleted_at is null
                and e.patient_id != '{{ var("test_patient") }}'
        )
        or exists (
            select 1
            from {{ source('tamanu', 'patient_ongoing_prescriptions') }} pop
            join {{ source('tamanu', 'patients') }} pt on pt.id = pop.patient_id
            where pop.prescription_id = p.id
                and pop.deleted_at is null
                and pt.deleted_at is null
                and pop.patient_id != '{{ var("test_patient") }}'
        )
    )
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
