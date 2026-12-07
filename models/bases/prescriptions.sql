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
{{ prescriptions_base(network=none) }}
