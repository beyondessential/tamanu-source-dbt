{% macro encounter_prescriptions_dataset(network=none) %}

select
    ep.encounter_id,
    ep.prescription_id,
    pr.datetime,
    p.id as patient_id,
    p.display_id,
    p.first_name,
    p.last_name,
    p.date_of_birth,
    date_part('year', age(pr.datetime, p.date_of_birth)) as age,
    p.sex,
    coalesce(pd.primary_contact_number, pd.secondary_contact_number) as contact_number,
    vil.id as village_id,
    vil.name as village,
    l.facility_id,
    f.name as facility,
    ep.is_selected_for_discharge,
    pr.medication_id,
    m.code as medication_code,
    m.name as medication,
    pr.prescriber_id,
    prescriber.display_name as prescriber,
    pr.route,
    pr.quantity,
    pr.repeats,
    pr.is_ongoing,
    pr.is_prn,
    pr.is_variable_dose,
    pr.dose_amount,
    pr.dosing_unit,
    pr.dispensing_unit,
    pr.unit_conversion,
    pr.frequency,
    pr.is_discontinued,
    pr.discontinued_by_id,
    pr.discontinuing_reason,
    pr.discontinued_datetime,
    ongoing_link.ongoing_prescription_id,
    ongoing.is_discontinued as ongoing_is_discontinued,
    ongoing.discontinuing_reason as ongoing_discontinuing_reason
from {{ partition_ref('encounter_prescriptions', network) }} ep
join {{ partition_ref('encounters', network) }} e on e.id = ep.encounter_id
join {{ ref("patients") }} p on p.id = e.patient_id
join {{ partition_ref('prescriptions', network) }} pr on pr.id = ep.prescription_id
join {{ partition_ref('locations', network) }} l on l.id = e.location_id
-- BL-009 (specs/reports/encounter-prescription-discharge-summary.md): the facility
-- partition is applied here, so the sensitive report needs no parameter for it
join {{ partition_ref('facilities', network) }} f 
    on f.id = l.facility_id
left join {{ ref('patient_additional_data') }} pd on pd.patient_id = p.id
left join {{ ref('reference_data') }} vil on vil.id = p.village_id
-- prescriber_id is nullable, so this must stay a left join or prescriptions
-- recorded without a prescriber would drop out of the dataset entirely
left join {{ ref('users') }} prescriber on prescriber.id = pr.prescriber_id
join {{ ref("reference_data")}} m on m.id = pr.medication_id
-- Sending an ongoing medication to pharmacy copies it into an encounter prescription; a later
-- discontinue is saved on the ongoing original, not the copy. One row per copy keeps the
-- dataset's grain if the copy sits on more than one pharmacy order.
left join (
    select distinct on (prescription_id)
        prescription_id,
        ongoing_prescription_id
    from {{ partition_ref('pharmacy_order_prescriptions', network) }}
    where ongoing_prescription_id is not null
    order by prescription_id, ongoing_prescription_id
) ongoing_link on ongoing_link.prescription_id = pr.id
left join {{ partition_ref('prescriptions', network) }} ongoing
    on ongoing.id = ongoing_link.ongoing_prescription_id

{% endmacro %}
