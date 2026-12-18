select
    md.metric_id,
    trim(t.d) as offending_disaggregation
from {{ ref('metric_definitions') }} md
cross join lateral unnest(string_to_array(md.disaggregations, ',')) t (d)
where trim(t.d) not in (
        'age_group',
        'age_group__who_primary_classification',
        'sex',
        'facility_id',
        -- opd_visit's raw location, one level finer than facility -- lets a consumer join
        -- to an area/clinic lookup later without this model resolving that join itself.
        -- First metric__ disaggregation finer than facility.
        'location_id',
        'dhis_ncd_category',
        -- ed_visit's and opd_visit's admission outcome, carried as a disaggregation on
        -- per-encounter rows rather than as its own metric_id.
        'is_admitted',
        -- opd_visit's clinician: who saw the patient in the outpatient department, and
        -- separately who admitted them. The Tamanu user id as the stable key and the display
        -- name alongside it, resolved through ref__provider -- the same code/label pairing
        -- diagnosis and procedure make, so a consumer charting by clinician needs no join.
        'clinician_id',
        'clinician_name',
        'admission_clinician_id',
        'admission_clinician_name',
        -- opd_visit's system-discharge flag: the discharge was written by Tamanu's
        -- outpatient discharger rather than by a clinician, so the encounter end is the
        -- sweep's clock and any duration taken from it is an artefact.
        'is_auto_discharge',
        -- ed_visit's triage acuity category
        'triage_score',
        -- ed_visit's arrival hour
        'ed_start__hour',
        -- opd_visit's visit start hour, the same 0-23 convention as ed_start__hour
        'visit_start__hour',
        -- lab_order's and lab_test's request placement hour, the same 0-23 convention as
        -- ed_start__hour, and whether the request was placed at a weekend (MAUI-7145)
        'requested__hour',
        'requested__is_weekend',
        -- ed_stay's encounter discharge disposition
        'discharge_disposition',
        -- inpatient_transfer's location groups moved from and to, as the Tamanu ids, and
        -- whether the move brought the patient into the group for the first time in the stay
        'from_location_group_id',
        'to_location_group_id',
        'is_first_arrival_in_location_group',
        -- inpatient_admission's ward (department) the patient was admitted to
        'admission_ward_id',
        -- inpatient_admission's referral source, carried as recorded
        'admission_source',
        -- inpatient_admission's admission-mode flag: a prior ED/triage/observation phase
        'is_admitted_via_emergency',
        -- inpatient_admission's principal diagnosis, grouped to its ICD-10 chapter
        'principal_diagnosis__icd10_chapter',
        -- death's maternal flags from the death record: pregnant, and pregnancy contributed
        'was_pregnant',
        'pregnancy_contributed',
        -- encounter_diagnosis's diagnosis, grouped to its ICD-10 chapter and block
        'diagnosis__icd10_chapter',
        'diagnosis__icd10_block',
        -- inpatient_admission's 30-day readmission flag: true where the same patient's
        -- immediately preceding admission discharged no more than 30 days before this one
        -- started
        'is_readmission_within_30_days',
        -- the same flag over a 14-day window
        'is_readmission_within_14_days',
        -- program_registry_enrolment's registry: which programme the enrolment is in. One
        -- metric serves every registry a deployment configures, so the registry is a
        -- disaggregation rather than a metric_id per programme.
        'registry_code',
        -- program_registry_enrolment's cascade position -- the registry's own clinical status
        -- list, which no metric can enumerate for a registry it has not seen.
        'clinical_status_code',
        -- program_registry_enrolment's registration state, active or inactive
        'registration_status',
        -- program_registry_enrolment's currently-at: the facility or village the patient is
        -- followed at now, which is not necessarily the one that registered them
        -- (facility_id). Read with currently_at_type, which names which of the two it is.
        'currently_at_id',
        'currently_at_type',
        -- program_registry_enrolment's exit provenance: whether the enrolment's end was
        -- recorded as a deactivation or inferred from the change log. Grouped by a service
        -- auditing a retention figure, so it is part of the contract rather than incidental.
        'episode_end_source',
        -- program_registry_census's month-end provenance and entry flag: how the state at a
        -- month end was read, and whether the month is the one the enrolment began in.
        'state_basis',
        'is_new_enrolment',
        -- program_registry_condition_census's condition, its category as at the month end, and
        -- how that category was read.
        'condition_code',
        'condition_category_code',
        'category_basis',
        -- who_dak_hiv_dsd_retention_*: whole months since the client's DSD model started, so a
        -- consumer selects Annex C's 12/24/36/48/60-month cohort rather than the model carrying
        -- five near-identical metrics.
        'months_on_dsd',
        -- who_dak_hiv_art_on_art_key_population: the DAK's key population member type. A
        -- MultiSelect, so the metric counts client-population pairs -- see its registry row.
        'key_population',
        -- sti_*_test's screening outcome: whether any countable test for that infection in
        -- the reporting month indicated infection.
        'is_positive',
        -- hiv_screening_test's retesting flag: whether the patient has an earlier countable
        -- screening test. NULL on the confirmatory IDs.
        'is_repeat_test',
        -- sti_*_test's treatment stage -- Treated, Untreated, or Not applicable where the
        -- patient did not test positive. The cascade's third stage, carried as a
        -- disaggregation rather than as a metric_id per stage.
        'treatment_status',
        -- encounter_diagnosis's encounter type -- splits morbidity by setting without a
        -- metric per setting. It is the encounter's type as it now stands, not the phase the
        -- diagnosis was recorded in: Tamanu updates it in place, so an ED-phase diagnosis on
        -- a patient later admitted reads as 'admission' (metric__encounter_diagnosis BL-005).
        'encounter_type',
        -- the encounter's OMOP Visit concept and its name, from clinical__visit_occurrence
        'visit_concept_id',
        'visit_concept_name',
        -- the OMOP Visit concept of the segment an event is attributed to, and its name from
        -- map__omop_visit_type: the setting as OMOP states it, so no model relabels it
        'visit_detail_concept_id',
        'visit_detail_concept_name',
        -- diagnosis's recorded diagnosis, as code and as readable label. Emitted ungrouped:
        -- deployments differ in what they code diagnoses with, so any chapter or block
        -- grouping is applied downstream over diagnosis_code rather than registered here.
        'diagnosis_code',
        'diagnosis',
        -- diagnosis's reference-data id, the key a deployment's own diagnosis grouping (such
        -- as surveillance syndromes) is mapped on, since a code can repeat across code systems
        'diagnosis_id',
        -- diagnosis's certainty -- confirmed, suspected and the rest of the deployment's
        -- list. Disproven and in-error diagnoses never reach the metric.
        'diagnosis_certainty',
        -- diagnosis's principal/secondary flag, so a casemix view can count each encounter
        -- once without a separate primary-diagnosis metric.
        'is_primary',
        -- birth's delivery mode, attendant, place of birth and single/plural outcome
        -- (MAUI-6838). Raw source values, ungrouped -- relabelling is the consumer's.
        'birth_delivery_type',
        'attendant_at_birth',
        'registered_birth_place',
        'birth_type',
        -- procedure's recorded procedure, as code and as readable label. Emitted ungrouped,
        -- the same reasoning as diagnosis/diagnosis_code above.
        'procedure',
        'procedure_code',
        -- pharmacy_order's whether-any-fill-recorded flag, the companion of its time-to-first-dispense
        'has_dispense',
        -- procedure's completion flag
        'is_completed',
        -- lab_test's test identity, as code and as readable label. Emitted ungrouped: test
        -- catalogues are deployment reference data, so any panel or category grouping is
        -- applied downstream rather than registered here.
        'lab_order',
        'lab_order_code',
        -- lab_test's test type, as code and as readable label, and the panel it was ordered in,
        -- each as recorded and ungrouped ('Not in a panel' for a test ordered on its own)
        'lab_test',
        'lab_test_code',
        'lab_test_panel',
        'lab_test_panel_code',
        -- lab_order's and imaging_request's request lifecycle status and, for a cancelled
        -- request, its reason, as recorded
        'request_status',
        'cancellation_reason',
        -- imaging_request's priority (e.g. routine, urgent), as recorded (MAUI-7122)
        'priority',
        -- prescription_discontinuation's recorded reason, as recorded and ungrouped
        'discontinuing_reason',
        -- lab_test's request-level category (e.g. Haematology), as recorded
        'lab_test_category',
        -- lab_test's panel flag: whether the test arrived as part of a bundled panel order, so
        -- a consumer counting clinical acts rather than laboratory workload can separate them
        'is_panel',
        -- immunisation_dose's antigen
        'disease',
        -- immunisation_dose's EPI-style age cohort, banded in months
        'age_group__who_epi_schedule',
        -- immunisation_dose's schedule dose position (e.g. 'Dose 1', 'Dose 2')
        'dose_label',
        -- immunisation_dose's patient home village, distinct from facility_id
        'patient_location_id',
        -- immunisation_refusal's reason a dose was not given
        'reason',
        -- immunisation_dose's / _refusal's scheduled vaccine: its drug id, display label and
        -- schedule category (Routine / Catchup / Campaign), from vaccine_schedules (MAUI-7034)
        'vaccine_id',
        'vaccine_label',
        'vaccine_category',
        -- immunisation_dose's / _refusal's given-elsewhere flag: recorded as given outside this
        -- deployment's service, counted but flagged so a consumer can exclude it (MAUI-7034).
        -- facility_source and location_group_id, alongside it, are already allowed (death's;
        -- encounter's).
        'is_given_elsewhere',
        -- pharmacy_order's ordered drug, as code and as readable label. Emitted ungrouped: no
        -- therapeutic-class reference mapping exists yet, the same reasoning
        -- diagnosis/diagnosis_code and procedure/procedure_code use.
        'drug_source_value',
        'drug_source_name',
        -- opd_imaging_request's modality, as readable label and as raw Tamanu code
        'imaging_type',
        'imaging_type_code',
        -- opd_imaging_request's aggregated body area/study area
        'imaging_area',
        -- department, added to opd_visit/opd_diagnosis/procedure/opd_imaging_request/
        -- pharmacy_order/inpatient_admission/lab_test (MAUI-6909): the encounter's or
        -- qualifying segment's own department (e.g. Dental), resolved to a name so a
        -- consumer scopes to one department via metric_filters.
        'department',
        -- clinician, added to opd_visit/inpatient_admission (MAUI-6909) and ed_visit
        -- (MAUI-6907): the encounter's, admission segment's or ED intake segment's own
        -- clinician, resolved to a name for a "by clinician" card.
        'clinician',
        -- procedure's clinician and anaesthetist, resolved to names through ref__provider, and
        -- its anaesthetic, resolved to its reference-data name (MAUI-7122)
        'procedure_clinician',
        'procedure_anaesthetist',
        'anaesthetic',
        -- ed_visit's triage chief complaint, resolved to its reference-data name (MAUI-6858)
        'chief_complaint',
        -- the clinician's designations (e.g. Dentist), comma-separated, on encounter and
        -- opd_visit, and the admitting clinician's on opd_visit (MAUI-6906)
        'clinician_designation',
        'admission_clinician_designation',
        -- encounter's location group (area), id and name (MAUI-6906); the name also on
        -- opd_visit, opd_diagnosis and outpatient_appointment (MAUI-7131), procedure's own
        -- location's group and imaging_request (MAUI-7122)
        'location_group_id',
        'location_group_name',
        -- inpatient_admission's / _separation's admission location group (ward/area), by name
        -- (MAUI-7131)
        'admission_location_group_name',
        -- and the same groups by raw Tamanu id, for consumers keyed on id (MAUI-7177)
        'admission_location_group_id',
        'discharge_location_group_id',
        -- and the group of the ward the patient was in at the end of the admission day, by
        -- name and id (MAUI-7122)
        'admission_day_end_location_group_name',
        'admission_day_end_location_group_id',
        -- inpatient_separation's discharge location group: the ward/area the patient was
        -- discharged from, by name (MAUI-7122)
        'discharge_location_group_name',
        -- opd_visit's referral source, carried as recorded, as admission_source is (MAUI-7131)
        'referral_source',
        -- outpatient_appointment's Tamanu status as recorded (e.g. No-show) and its appointment
        -- type, resolved to a name (MAUI-7131)
        'appointment_status',
        'appointment_type',
        -- birth's flag that the newborn's linked mother has a recorded diabetes condition
        -- (ICD-10 E10-E14, O24) (MAUI-7132)
        'is_mother_diabetic',
        -- death's primary cause from the death record, as recorded, with its reference-data
        -- code alongside so a consumer can scope to one cause by code (MAUI-6906).
        'primary_cause',
        'primary_cause_code',
        -- death's place of death (health facility or outside one) and manner of death, from
        -- the death record (MAUI-6906).
        'place_of_death',
        'manner_of_death',
        -- death's facility source: whether the facility came from the death record or from the
        -- encounter the patient died in (MAUI-6906).
        'facility_source',
        -- billing (MAUI-6911): the invoice's status.
        'invoice_status',
        -- billing's encounter department as the Tamanu id, so a deployment groups
        -- departments (e.g. Dental) by id in its data table.
        'department_id',
        -- active_user's and user_login's user columns: the user's designation as id and
        -- readable label, their role, and their visibility status, so a consumer can restrict
        -- to activated, non-admin users.
        'designation_id',
        'designation',
        'role_id',
        'visibility_status',
        -- hiv_viral_load's test type and the result's suppression status
        'test_type',
        'suppression_status',
        -- sti_*_screening_coverage's flag: whether the key population patient was tested.
        'tested',
        -- inpatient_separation's same-day flag: admitted and discharged on the same day, so
        -- an overnight-only average length of stay can exclude those stays.
        'is_same_day',
        -- Interplast's surgical activity metrics (MAUI-7117): the patient's recorded country,
        -- the reporting category of the screening's diagnosis, whether the screening selected
        -- the patient for surgery, and which surgical procedure form (1st, 2nd or 3rd) a
        -- procedure was recorded on, and whether a First Surgical Procedure followed the
        -- screening (a surgical patient), and the screening's Type of consult (Surgical or
        -- Allied Health).
        'country_id',
        'reporting_category',
        'is_selected_for_surgery',
        'procedure_sequence',
        'has_first_surgical_procedure',
        'consult_type',
        -- survey_response's survey type: a consumer splits forms, referral forms and vitals by it
        'survey_type',
        -- referral's status as recorded, 'Not recorded' when absent
        'referral_status',
        -- program_registry_status_change's registry, as the program registry id
        'program_registry_id',
        -- inpatient_census's and inpatient_available_bed's bed flag: the location holds one
        -- patient, so occupancy counts the patients who are in a bed
        'is_bed',
        -- inpatient_census_snapshot's time of day, as 'HH:MM' in the deployment's local time
        'snapshot_time'
    )
