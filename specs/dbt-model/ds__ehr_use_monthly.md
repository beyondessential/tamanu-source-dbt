# dbt Model Spec: `ds__ehr_use_monthly`

## Purpose

One table of monthly counts of EHR use for the BES IO 1.1 and IO 1.3 Tupaia visuals: patients,
clinical encounters, clinical events by type, referrals, users, and patients with more than one
encounter or facility. It stacks the existing metrics and the new per-measure metrics into
one shape, so each deployment exposes a single data table. It replaces data-staging
`bes__phr_mel_1_1` and `bes__phr_mel_1_3`; IO 1.3 is this table filtered to women.

**Who consumes it?** The BES IO 1.1 and IO 1.3 matrices, and the Tamanu MEL Report Export
dashboard items, through a Tupaia data table per deployment [TBD: OQ-002].

## Identity

| Field | Value |
|---|---|
| **Name** | `ds__ehr_use_monthly` [TBD: OQ-001] |
| **Type** | dbt model |
| **Layer** | `ds` (consumer-shaped dataset over `metric__`; the first `ds__` model to read `metric__` models) |
| **Materialisation** | env-aware (BL-009) |
| **Status** | `implemented` |
| **Owner** | `bes-maui` |
| **Linear issue** | [MAUI-7255](https://linear.app/bes/issue/MAUI-7255) |
| **Repo** | `tamanu-source-dbt` |
| **Created** | 2026-11-30 |
| **Last updated** | 2026-12-08 |

## Grain

**One row per:** `measure` × month × `facility_id` × `sex`, for every month from the first month
that combination has an event up to the current month. `facility_id` and `sex` may be NULL and
still form their own combination.

## Inputs

| Reference | Measures it feeds |
|---|---|
| `metric__patient_registration` | patients |
| `metric__encounter` | clinical encounters |
| `metric__note` | notes |
| `metric__procedure` | procedures |
| `metric__lab_order` | lab requests received and resulted |
| `metric__imaging_request` | imaging requests received and resulted |
| `metric__prescription` | medications documented |
| `metric__immunisation_dose`, `metric__immunisation_refusal` | vaccinations recorded |
| `metric__birth` | births registered |
| `metric__survey_response` | forms, referral forms, vitals |
| `metric__death` | deaths recorded |
| `metric__encounter_diagnosis` | diagnoses recorded |
| `metric__encounter_document` | documents attached to an encounter |
| `metric__program_registry_enrolment` | patients added to a program registry |
| `metric__program_registry_status_change` | registry status changes |
| `metric__referral` | referrals and referrals completed |
| `metric__user_account` | users |
| `metric__patient_repeat_encounter` | patients with more than one clinical encounter |
| `metric__patient_multi_facility_encounter` | patients seen at more than one facility |

Each source is read through `period_start`, `facility_id`, `sex` and `value_numeric`, plus the
columns its BL-002 rule names (`metric_id`, `encounter_type`, `survey_type`, `is_completed`,
`period_end`, `lab_request_id`).

## Output schema

| Column | Type | Description | Tests |
|---|---|---|---|
| `measure` | text | Measure code (BL-002) | `not_null`, `accepted_values` |
| `measure_group` | text | The group BL-002 assigns: `clinical_event` for the event types, `referrals` for both referral measures, otherwise the measure itself | `not_null` |
| `measure_label` | text | Display label (BL-002) | `not_null` |
| `period_start` | date | First day of the month | `not_null` |
| `period_granularity` | text | Constant `'month'` | |
| `facility_id` | varchar(255) | Facility, as the source metric attributes it. NULL means the event has no facility (BL-006), never a roll-up | |
| `sex` | text | Lower-cased sex; `'not recorded'` when absent; NULL for `users` (BL-007) | `not_null` except `users` |
| `value_numeric` | numeric | Count in the month | `not_null`, `>= 0` |
| `cumulative_value` | numeric | Count up to and including the month, across all history (BL-005) | `not_null` |

## Business logic

- **BL-001:** Every measure comes from its own `metric__` model; this model applies only the
  filters and date choices below and recomputes no event logic.
- **BL-002 (measures):**

  | `measure` | `measure_group` | Source and rule |
  |---|---|---|
  | `patients` | `patients` | `metric__patient_registration` |
  | `clinical_encounters` | `clinical_encounters` | `metric__encounter` where `encounter_type` is `admission`, `clinic`, `emergency`, `observation` or `triage` |
  | `notes` | `clinical_event` | `metric__note` |
  | `procedures` | `clinical_event` | `metric__procedure` |
  | `lab_requests_received` | `clinical_event` | `metric__lab_order`, distinct `lab_request_id`, dated by `period_start` |
  | `lab_requests_resulted` | `clinical_event` | `metric__lab_order` where `is_completed`, distinct `lab_request_id`, dated by `period_end` (BL-004) |
  | `imaging_requests_received` | `clinical_event` | `metric__imaging_request`, dated by `period_start` |
  | `imaging_requests_resulted` | `clinical_event` | `metric__imaging_request` where `is_completed`, dated by `period_end` (BL-004) |
  | `medications` | `clinical_event` | `metric__prescription` |
  | `vaccinations` | `clinical_event` | `metric__immunisation_dose` + `metric__immunisation_refusal` |
  | `births` | `clinical_event` | `metric__birth` where `metric_id = 'birth'` (the model also emits subsets of births) |
  | `forms` | `clinical_event` | `metric__survey_response` where `survey_type` is `programs` or `obsolete` |
  | `referral_forms` | `clinical_event` | `metric__survey_response` where `survey_type` is `referral` [TBD: see MAUI-7255] |
  | `vitals` | `clinical_event` | `metric__survey_response` where `survey_type` is `vitals` |
  | `deaths` | `clinical_event` | `metric__death` |
  | `diagnoses` | `clinical_event` | `metric__encounter_diagnosis` |
  | `documents` | `clinical_event` | `metric__encounter_document` (documents attached to an encounter only, as the old model counted) |
  | `registry_enrolments` | `clinical_event` | `metric__program_registry_enrolment`, dated by `period_start` |
  | `registry_status_changes` | `clinical_event` | `metric__program_registry_status_change` |
  | `referrals` | `referrals` | `metric__referral` |
  | `referrals_completed` | `referrals` | `metric__referral` where `is_completed` |
  | `users` | `users` | `metric__user_account` |
  | `patients_repeat_encounter` | `patients_repeat_encounter` | `metric__patient_repeat_encounter` |
  | `patients_multi_facility` | `patients_multi_facility` | `metric__patient_multi_facility_encounter` |

- **BL-003 (counting):** `value_numeric` is the sum of the source rows' `value_numeric` in the
  month, except the two lab measures, which count distinct `lab_request_id` so a request with
  several order lines counts once. A request's lines share its `period_start` and `period_end`,
  so they fall in the same month.
- **BL-004 (resulted with no closing time):** a resulted lab or imaging request whose
  `period_end` is NULL (published or completed with no recorded time) is dated by its
  `period_start`.
- **BL-005 (cumulative):** `cumulative_value` is the running total of `value_numeric` for the
  same `measure`, `facility_id` and `sex`, over all history, matching NULL to NULL; a month with
  no events carries the previous total.
- **BL-006 (facility):** `facility_id` is taken from the source metric unchanged. It is NULL
  for patients, users, home births, deaths with no facility, and registrations followed
  at a village.
- **BL-007 (sex):** `sex` is lower-cased so `'female'` selects women whatever the deployment's
  casing; NULL becomes `'not recorded'` so a Tupaia array filter keeps the row. `users` has no
  sex and stays NULL.
- **BL-008 (months):** months run in deployment-local time and end at the current month, or at
  the combination's last event month if an event is dated later. A row with no date is not
  counted; a row dated in the future counts only in its own month.
- **BL-009 (materialisation and classification):** materialised as a `table` on `analytics*`
  targets and a `view` otherwise, set in the model's own config because `datasets` default to
  `view`. Classified `internal`: rows are counts by month, facility and sex with no subject id,
  so the `restricted` sources it reads (`metric__birth`, `metric__immunisation_dose`) identify
  no one through it.
- **BL-010 (sensitive facilities):** each measure covers the facilities its source metric
  covers; this model adds no partition filter [TBD: see MAUI-7255].

## Acceptance criteria

| ID | Criterion | Implements | Test type |
|---|---|---|---|
| AC-001 | `measure`, `period_start`, `facility_id`, `sex` is unique | Grain | `dbt_utils.unique_combination_of_columns` (error) |
| AC-002 | `measure` is one of the BL-002 values | BL-002 | `accepted_values` |
| AC-003 | `cumulative_value` never decreases month to month for a combination | BL-005 | singular model invariant |
| AC-004 | For each measure read one-to-one from a metric, summed `value_numeric` equals the metric's own count | BL-001, BL-002 | singular logical integrity |
| AC-005 | A lab request with several lines counts once | BL-003 | unit test |
| AC-006 | A resulted request with no `period_end` lands in its request month | BL-004 | unit test |
| AC-007 | A gap month carries the previous cumulative total, including for a NULL `facility_id` combination | BL-005, BL-006 | unit test |
| AC-008 | On each deployment's replica, monthly totals reconcile with `bes__phr_mel_1_1` for overlapping months, every class of mismatch explained by a listed difference | All | manual reconciliation, results on the Linear card |

The data tests (AC-001 to AC-004) run on `analytics*` targets, as the metric data tests do, or where
`metric_data_tests` is set. Off analytics the model is a view over the metrics it reads, so each
test re-runs all of them.

## Differences from `bes__phr_mel_1_1`

The old model reported country totals, so facility attribution changed its numbers only through
rows it dropped when a location did not resolve. Both models read the same bases, so deleted
records and the test patient are excluded in both.

| Measure | Old rule | New rule |
|---|---|---|
| Rows dropped | Events whose location did not resolve, or whose patient was missing | Events whose encounter has no segment (event metrics) |
| Clinical encounters | Any of the five types at any point in the encounter's history, so an encounter with no history rows was never counted | The encounter's current type, so an encounter with no history rows is counted |
| Continuity measures | Same history-based encounter type rule | The encounter's current type, as for clinical encounters |
| Facility of an encounter's events | Notes: the location at the note's time from the encounter history, else the encounter's current location. Forms, vitals, referral forms and documents: the encounter's current location | The `clinical__visit_detail` segment active at the event time, clamped to the encounter's first segment when the event is earlier than every segment |
| Procedures | Dropped when the procedure had no location | Counted, facility from the segment |
| Lab requests received | Every request, including deleted and entered-in-error | Excludes deleted and entered-in-error, and requests with no test or panel |
| Lab requests resulted | Dated by the latest log entry for the current status | Dated by the publish time (BL-004 fallback) |
| Imaging requests received | Every request, including deleted and entered-in-error; dropped when outside every encounter segment | Excludes deleted and entered-in-error; clamped to the first segment |
| Imaging requests resulted | Dated by the first result, else the request time | Dated by the first result, else the request time (BL-004) |
| Vaccinations | Given, not given and unknown | Given and not given |
| Births | Dated by date of birth; no date, no row | Dated by date of birth, else registration date |
| Documents | Labelled patient letters but counted every document; dropped when the document had no encounter | The same documents and label: every document attached to an encounter, labelled patient letter creation |
| Registry enrolments | Every registration | Excludes registrations recorded in error |
| Registry status changes | The first version counted when it had a status, so an enrolment with a status also counted as a status change; dated in the database session's timezone | Only a status that differs from the previous version; dated in deployment-local time |
| Patients | Dated by the earliest change-log time in the database session's timezone | The same change-log time, in deployment-local time |
| Users | Every user, including the system user; dated by the earliest change-log time in the database session's timezone | The system user excluded; the same change-log time, in deployment-local time |
| Sensitive facilities | Counted | Counted only where the source metric covers them: births, deaths, vaccinations, patients and users; `metric__program_registry_enrolment` is partitioned and the other metrics read the standard partition (`sensitive-facility-partition.md` BL-020 to BL-022) |
| Records with no date, or dated before 1995 or more than ten years ahead | Counted in every month | No date: not counted. Any other date: counted in its own month, so a future date is not in the current totals. Applies from December 2026 |
| Breakdown | Country totals; women only in a separate model | Facility and sex on every row |

## Labels

The Tupaia visuals show the old labels. `measure_label` uses the new wording below; the visual
change decides which wording the matrix shows.

| `measure` | Old label (`bes__phr_mel_1_1`, `ds__clinical_events`) | `measure_label` |
|---|---|---|
| `patients` | Number of patients in Tamanu | Patients registered |
| `clinical_encounters` | Number of clinical encounters in Tamanu | Clinical encounters |
| `notes` | Notes recorded | Notes recorded |
| `procedures` | Procedures recorded | Procedures recorded |
| `lab_requests_received` | Lab requests received | Lab requests received |
| `lab_requests_resulted` | Lab requests resulted | Lab requests resulted |
| `imaging_requests_received` | Imaging requests received | Imaging requests received |
| `imaging_requests_resulted` | Imaging requests resulted | Imaging requests resulted |
| `medications` | Medication documented | Medications documented |
| `vaccinations` | Vaccination recorded | Vaccinations recorded |
| `births` | Birth registration | Births registered |
| `forms` | Form completed | Forms completed |
| `referral_forms` | Referrals submitted | Referral forms submitted |
| `vitals` | Vitals recorded | Vitals recorded |
| `deaths` | Deaths record | Deaths recorded |
| `diagnoses` | Diagnoses recorded | Diagnoses recorded |
| `documents` | Patient letter creation | Patient letter creation |
| `registry_enrolments` | Patients added to program registry | Patients added to a program registry |
| `registry_status_changes` | Status changed on program registry | Program registry status changes |
| `referrals` | Number of referrals | Referrals |
| `referrals_completed` | Used for % referrals followed up | Referrals completed |
| `users` | Number of Tamanu users | User accounts |
| `patients_repeat_encounter` | Number of patients with >1 clinical encounter (multiple visits) | Patients with more than one clinical encounter |
| `patients_multi_facility` | Number of patients with a clinical encounter from >1 health facility (multiple sites) | Patients seen at more than one facility |

The old clinical events matrix row is the sum over `measure_group = 'clinical_event'`.

## Lineage

```
existing metric__ models ─┐
new per-measure metric__ ─┴─► ds__ehr_use_monthly ─► Tupaia data table ─► BES IO 1.1, IO 1.3, MEL Report Export
```

## Out of scope

Tupaia visual changes, the data table or copy-job change in data-lake, and deployments not on the
analytics pipeline. Each has its own change linked from the Linear card.

## Open questions

| ID | Question | Owner | Due |
|---|---|---|---|
| OQ-001 | Is `ds__ehr_use_monthly` the right name? | bes-maui | 2026-12-07 |
| OQ-002 | Does Tupaia read this through one data table per deployment (D9), from which schema, or does the BES copy job keep copying it into the BES warehouse? | bes-maui | 2026-12-07 |

## Change log

| Date | Author | Change |
|---|---|---|
| 2026-11-30 | bes-maui | Initial draft |
| 2026-12-03 | bes-maui | `documents` reads `metric__encounter_document`, so only documents attached to an encounter count, labelled patient letter creation as in the old model |
| 2026-12-08 | bes-maui | Data tests run on `analytics*` targets, or where `metric_data_tests` is set, as the metric data tests do |
