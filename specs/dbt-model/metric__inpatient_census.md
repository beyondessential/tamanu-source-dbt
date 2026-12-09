# dbt Model Spec: `metric__inpatient_census` (canonical definition)

## Purpose

The daily ward census: which admitted patients were in which ward (Tamanu location group) on each
day, and how many beds each ward had. One row per admitted patient per day, placed in the ward
they occupied at the end of that day, and one row per bed per day, so a dashboard can show
patients per ward per day and form bed occupancy as occupied bed days over available bed days.

## Identity

| Field | Value |
|---|---|
| **Name** | `metric__inpatient_census` (2 registered indicators) |
| **Type** | dbt model (canonical definition) |
| **Layer** | `metrics` (D5 wide format, per-subject-day grain) |
| **Materialisation** | env-aware — `incremental` on `analytics*`, `view` everywhere else |
| **Status** | `implemented` |
| **Owner** | Maui team (`bes-maui`) |
| **Linear issue** | [MAUI-7122](https://linear.app/bes/issue/MAUI-7122) |
| **Repo** | `tamanu-source-dbt` |
| **Created** | 2026-12-09 |

| `metric_id` | Unit | Measures |
|---|---|---|
| `inpatient_census` | count | Admitted patients in a ward on a day (always 1 per row). Summed over days it is patient days — occupied bed days |
| `inpatient_available_bed` | count | Beds a ward had on a day (always 1 per row). Summed over days it is available bed days |

## Definition sources

| Element | `definition_source` | Concept |
|---|---|---|
| `inpatient_census` | `BES` | The hospital daily inpatient census: patients present at the census-taking time, plus patients admitted and discharged on the same day. Per stay it sums to AIHW [270045](https://meteor.aihw.gov.au/content/270045) "Number of patient days" |
| `inpatient_available_bed` | `BES` | A bed is a Tamanu location that holds one patient (`max_occupancy = 1`), the rule Tamanu's bed management occupancy figure uses |

## Grain

**One row per `(metric_id, subject_id, period_start)`**, asserted by AC-001 at `error` severity.
`subject_id` is the encounter id on `inpatient_census` and the location id of the bed on
`inpatient_available_bed`.

## Output schema

D5 wide format, plus disaggregations.

| Column | Type | Notes |
|---|---|---|
| `metric_id` | text | `inpatient_census` or `inpatient_available_bed`. FK → `metric_definitions.metric_id` (AC-003) |
| `variant_id` | text | NULL — the standard definition |
| `subject_id` | varchar(255) | Encounter id, or the bed's location id (grain). `not_null` (AC-004) |
| `period_start` | date | The census day (BL-006) |
| `period_end` | date | Equal to `period_start` (BL-006) |
| `period_granularity` | text | Constant `'day'` (AC-005) |
| `value_numeric` | numeric | Always `1` (BL-007, AC-006) |
| `value_boolean` | boolean | NULL |
| `facility_id` | varchar(255) | Facility of the location (BL-008). `not_null` (AC-007) |
| `sex` | varchar(255) | Patient's `clinical__person.gender_source_value`. NULL on `inpatient_available_bed` |
| `age_years` | integer | Age on the census day in whole completed years, a measure (BL-010). NULL on `inpatient_available_bed` |
| `location_id` | varchar(255) | The location occupied, or the bed (BL-008) |
| `location_group_id` | varchar(255) | Its location group — the ward — as the Tamanu id, NULL for a location in no group (BL-008) |
| `location_group_name` | text | The ward's name, `'Not recorded'` for a location in no group (BL-008, AC-008) |
| `department_id` | varchar(255) | Department of the segment (BL-009). NULL on `inpatient_available_bed` |
| `is_bed` | boolean | The location is a bed (BL-011). Always true on `inpatient_available_bed` (AC-009) |
| `is_same_day` | boolean | The row is a stay admitted and separated on one date (BL-003). NULL on `inpatient_available_bed` |

## Business logic

- **BL-001 (registration):** every emitted `metric_id` is registered in
  `documentations/metrics/inpatient.yml`.
- **BL-002 (census rule):** an admitted patient is counted on a day in the location they occupied
  at the end of that day, so each `clinical__visit_detail` segment typed as an inpatient visit
  (concept 9201) contributes every date from its start date to the day before its end date.
- **BL-003 (same-day stay):** an encounter whose inpatient segments are all closed, and whose
  earliest inpatient start and latest inpatient end fall on one date, contributes one row on that
  date in the location of its latest inpatient segment, with `is_same_day` true.
- **BL-004 (complete days):** no day after the last complete day is emitted, and a segment still
  open is counted through the last complete day.
- **BL-005 (spine start):** no day before `inpatient_census_spine_start` (default `2000-01-01`)
  is emitted.
- **BL-006 (reporting period):** `period_start` and `period_end` are both the census day, at
  `'day'` granularity.
- **BL-007 (count):** `value_numeric` is `1` per row, so a sum within one day is a census and a sum
  across days is patient days on `inpatient_census` and available bed days on
  `inpatient_available_bed`.
- **BL-008 (ward):** `location_id` is the segment's location, `location_group_id` and
  `location_group_name` are that location's group, and `facility_id` is its facility; a segment
  whose location does not resolve is excluded.
- **BL-009 (department):** `department_id` is the segment's department as the Tamanu id, NULL
  where none is recorded.
- **BL-010 (sex and age):** `sex` is the patient's recorded sex and `age_years` is their age on
  the census day in whole completed years, unbanded and NULL with no date of birth.
- **BL-011 (bed):** `is_bed` is true where the location's `max_occupancy` is `1`.
- **BL-012 (available beds):** `inpatient_available_bed` has one row per day for each location
  with `max_occupancy = 1` and `visibility_status = 'current'`, from the first census day at its
  facility to the last complete day.
- **BL-013 (current bed list):** the bed list is the one configured now, applied to every day.
- **BL-014 (occupancy is the consumer's):** bed occupancy is `sum(value_numeric)` over
  `inpatient_census` rows where `is_bed`, divided by `sum(value_numeric)` over
  `inpatient_available_bed` rows, at the consumer's grain.
- **BL-015 (classification):** the model is `classification: internal` and `pii: false`, like
  `metric__inpatient_admission`, covering standard facilities only
  (`specs/dbt-model/sensitive-facility-partition.md` BL-020).

Soft-deleted encounters and test patients never reach the model: `clinical__visit_detail` BL-001
drops them, with the history rows of an encounter that is filtered out.

For a stay whose segments from admission to discharge are all inpatient, the census rows sum to
`metric__inpatient_admission`'s `patient_days`.

## Acceptance criteria

| ID | Criterion | Implements | Test type |
|---|---|---|---|
| AC-001 | One row per `(metric_id, subject_id, period_start)` | grain | `dbt_utils.unique_combination_of_columns` (`error`) |
| AC-002 | `metric_id` is `not_null` and one of the two registered ids | BL-001 | `not_null` + `accepted_values` |
| AC-003 | Every `metric_id` exists in `metric_definitions` | BL-001 | `relationships` (`error`) |
| AC-004 | `subject_id` and `period_start` are `not_null` | grain | `not_null` |
| AC-005 | `period_granularity` is `not_null` and `'day'`, and `period_end = period_start` | BL-006 | `not_null` + `accepted_values` + `expression_is_true` |
| AC-006 | `value_numeric` is `not_null` and `1` | BL-007 | `not_null` + `accepted_values` |
| AC-007 | `facility_id` is `not_null` | BL-008 | `not_null` |
| AC-008 | `location_group_name` is `not_null` | BL-008 | `not_null` |
| AC-009 | `is_bed` is `not_null`, and true on every `inpatient_available_bed` row | BL-011, BL-012 | `not_null` + `expression_is_true` |
| AC-010 | A patient moved between wards counts in the first ward up to the day before the move and in the second from the day of the move; a clinician handover, an ED segment and a segment whose location does not resolve add no row; ward, department, bed flag, sex and age resolve as specified | BL-002, BL-008–BL-011 | unit test `ac_010_metric__inpatient_census_ward_transfer` |
| AC-011 | A stay admitted and separated on one date is one row on that date, in its latest location, flagged `is_same_day`; a stay crossing one midnight is one row on its admission date, not flagged | BL-002, BL-003 | unit test `ac_011_metric__inpatient_census_same_day_stay` |
| AC-012 | An open stay is counted through the last complete day and not on the current day; a stay admitted and discharged on the current day has no row | BL-004 | unit test `ac_012_metric__inpatient_census_open_stay` |
| AC-013 | A stay spanning two month ends has one row per day from its admission date to the day before its separation date, and none before the spine start | BL-002, BL-005 | unit test `ac_013_metric__inpatient_census_spans_months` |
| AC-014 | Each current bed has one row per day from the facility's first census day to the last complete day; a location with no occupancy limit and a bed no longer current have none | BL-012, BL-013 | unit test `ac_014_metric__inpatient_census_available_beds` |
| AC-015 | The history of an encounter filtered out upstream yields no segment, so no census row | BL-002 | unit test `test_clinical__visit_detail_deleted_encounter_has_no_segment` |

## Registry entry

`inpatient_census` and `inpatient_available_bed` in `documentations/metrics/inpatient.yml`:
`kind: metric`, `unit: count`, `spec_path` pointing here. `subject_grain` is `visit-day` and
`location-day`. `disaggregations: facility_id, location_id, location_group_id,
location_group_name, is_bed`, plus `sex, department_id, is_same_day` on `inpatient_census`.

## Dependencies

| Ref | Layer | Role |
|---|---|---|
| `clinical__visit_detail` | `clinical/` | Encounter segments, their visit concept, dates, location and department (BL-002, BL-003, BL-009) |
| `clinical__person` | `clinical/` | Sex and date of birth (BL-010) |
| `locations` | `bases/` | Location group, facility, `max_occupancy` and `visibility_status` (BL-008, BL-011, BL-012) |
| `location_groups` | `bases/` | Location group name (BL-008) |
| `metric_definitions` | root | Registry; `metric_id` FK target (AC-003) |

The last complete day is the day before `get_current_date()`, which `test_current_date` pins.

## Consumers

| Consumer | Reads |
|---|---|
| Tupaia ward dashboards, through data tables in `tupaia-data-product` | Admitted patients per ward per day; bed occupancy per ward per day or month (BL-014) |

## Related

| Artefact | Relationship |
|---|---|
| `metric__inpatient_admission` | The admissions these days belong to; `subject_id` matches, and its `patient_days` is the per-stay sum of census rows |
| `metric__inpatient_transfer` | The moves between the wards a stay is counted in |
| `data-staging` `fct_encounter_census` | The predecessor census fact, which counts patients present at fixed clock times, so it has several figures a day and none for a stay between two of them |
| `data-staging` `fct_daily_active_encounters` | The predecessor occupancy fact, which counts an encounter of any type in every location it touched on a day, the discharge day included |

## Open questions

| ID | Question | Owner | Due |
|---|---|---|---|
| OQ-001 | Should the bed list be read as at each day from the location change log, so a ward's opened or closed beds are dated? | bes-maui | before a deployment reports occupancy over a period its bed list changed in |
| OQ-002 | Should the first available bed day be per ward rather than per facility, so a ward opened later has no capacity before it opened? | bes-maui | with OQ-001 |
