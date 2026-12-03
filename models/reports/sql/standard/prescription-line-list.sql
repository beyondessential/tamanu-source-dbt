{%- set network = none -%}
select
    to_char({{ to_user_selected_timezone('datetime') }}, '{{ var("date_format") }}') as "{{ translate_label('prescriptionDate') }}",
    display_id as "{{ translate_label('patientDisplayId') }}",
    first_name as "{{ translate_label('patientFirstName') }}",
    last_name as "{{ translate_label('patientLastName') }}",
    to_char(date_of_birth, '{{ var("date_format") }}') as "{{ translate_label('patientDateOfBirth') }}",
    age as "{{ translate_label('patientAge') }}",
    sex as "{{ translate_label('patientSex') }}",
    village as "{{ translate_label('patientVillage') }}",
    facility as "{{ translate_label('facility') }}",
    prescriber as "{{ translate_label('prescriptionPrescriberName') }}",
    is_selected_for_discharge as "{{ translate_label('prescriptionSelectedForDischarge') }}",
    medication_code as "{{ translate_label('encounterPrescriptionMedicationCode') }}",
    medication as "{{ translate_label('encounterPrescriptionMedication') }}",
    route as "{{ translate_label('prescriptionRoute') }}",
    quantity as "{{ translate_label('encounterPrescriptionQuantity') }}",
    repeats as "{{ translate_label('prescriptionRepeats') }}",
    is_ongoing as "{{ translate_label('prescriptionIsOngoing') }}",
    is_prn as "{{ translate_label('prescriptionIsPRN') }}",
    is_variable_dose as "{{ translate_label('prescriptionIsVariableDose') }}",
    dose_amount as "{{ translate_label('prescriptionDoseAmount') }}",
    dosing_unit as "{{ translate_label('prescriptionDosingUnit') }}",
    dispensing_unit as "{{ translate_label('prescriptionDispensingUnit') }}",
    unit_conversion as "{{ translate_label('prescriptionUnitConversion') }}",
    frequency as "{{ translate_label('prescriptionFrequency') }}",
    discontinuing_reason as "{{ translate_label('prescriptionDiscontinuingReason') }}",
    ongoing_is_discontinued as "{{ translate_label('prescriptionOngoingMedicationDiscontinued') }}",
    ongoing_discontinuing_reason as "{{ translate_label('prescriptionOngoingMedicationDiscontinuingReason') }}"
from {{ partition_ref('ds__encounter_prescriptions', network) }}
where
    {{ to_user_selected_timezone('datetime') }} >= {{ parameter('fromDate', default_value='2024-01-01', data_type='date') }}
    and {{ to_user_selected_timezone('datetime') }} <= {{ parameter('toDate', default_value='2024-01-31', data_type='date') }}
    and case when {{ parameter('facilityId') }} is null then true
        else facility_id = {{ parameter('facilityId') }}
    end
order by datetime desc
