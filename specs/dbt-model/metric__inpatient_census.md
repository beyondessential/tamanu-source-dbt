# dbt Model Spec: `metric__inpatient_census` (canonical definition)

## Purpose

The daily ward census: which admitted patients were in which ward (Tamanu location group) on each
day, and how many beds each ward had. One row per admitted patient per day, placed in the ward
they occupied at the end of that day, and one row per bed per day, so a dashboard can show
patients per ward per day and form bed occupancy as occupied bed days over available bed days. A
deployment that reads its wards at set times of day can also have the patients present at each of
those times.

## Identity

| Field | Value |
|---|---|
| **Name** | `metric__inpatient_census` (3 registered indicators) |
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
| `inpatient_census_snapshot` | count | Admitted patients in a ward at a configured time of day (always 1 per row). Emitted only where a deployment sets the times |

## Definition sources

| Element | `definition_source` | Concept |
|---|---|---|
| `inpatient_census` | `BES` | The hospital daily inpatient census: patients present at the census-taking time, plus patients admitted and discharged on the same day. Per stay it sums to AIHW [270045](https://meteor.aihw.gov.au/content/270045) "Number of patient days" |
| `inpatient_available_bed` | `BES` | A bed is a Tamanu location that holds one patient (`max_occupancy = 1`), the rule Tamanu's bed management occupancy figure uses |
| `inpatient_census_snapshot` | `BES` | A ward round or shift census: the patients in a ward at a set clock time |

## Grain

**One row per `(metric_id, subject_id, period_start, snapshot_time)`**, asserted by AC-001 at
`error` severity. `subject_id` is the encounter id on `inpatient_census` and
`inpatient_census_snapshot`, and the location id of the bed on `inpatient_available_bed`.
`snapshot_time` is NULL except on `inpatient_census_snapshot`.

## Output schema

D5 wide format, plus disaggregations.

| Column | Type | Notes |
|---|---|---|
| `metric_id` | text | `inpatient_census`, `inpatient_available_bed` or `inpatient_census_snapshot`. FK → `metric_definitions.metric_id` (AC-003) |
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
| `is_same_day` | boolean | The row is a stay admitted and separated on one date (BL-003). NULL on the other two `metric_id`s |
| `snapshot_time` | text | The time of day the patient was present at, as `HH:MM` (BL-016). NULL on the other two `metric_id`s |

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
  with `max_occupancy = 1`, from the first census day at its facility to the last complete day or
  the day before the bed was retired (BL-013), whichever is earlier.
- **BL-013 (retirement):** a bed is retired on the earlier of the dates its location and its
  location group stopped being `current`, each read from the change log as the first change since
  the record was last `current` that left its `visibility_status` not `current`.
- **BL-017 (retirement not logged):** a location or location group that is not `current` now and
  has no such change in the log is taken as retired on the date it was last updated.
- **BL-014 (occupancy is the consumer's):** bed occupancy is `sum(value_numeric)` over
  `inpatient_census` rows where `is_bed`, divided by `sum(value_numeric)` over
  `inpatient_available_bed` rows, at the consumer's grain.
- **BL-016 (snapshots):** for each `HH:MM` in the `inpatient_census_snapshot_times` var,
  `inpatient_census_snapshot` has one row per day for each inpatient segment that began at or
  before that time on that day and had not ended by it, within the days BL-004 and BL-005 allow;
  with the var empty, its default, there are no such rows.
- **BL-018 (snapshots are not patient days):** an `inpatient_census_snapshot` row carries the same
  ward, department, bed, sex and age columns as BL-008 to BL-011 give, and is never summed with
  `inpatient_census` or across snapshot times, which would count a patient more than once a day.
- **BL-015 (classification):** the model is `classification: internal` and `pii: false`, like
  `metric__inpatient_admission`, with no facility sensitivity filter, and a row carries the encounter and location ids as its only
  identifiers.

Soft-deleted encounters and test patients never reach the model: `clinical__visit_detail` BL-001
drops them, with the history rows of an encounter that is filtered out.

For a stay whose segments from admission to discharge are all inpatient, the census rows sum to
`metric__inpatient_admission`'s `patient_days`.

## Acceptance criteria

| ID | Criterion | Implements | Test type |
|---|---|---|---|
| AC-001 | One row per `(metric_id, subject_id, period_start, snapshot_time)` | grain | `dbt_utils.unique_combination_of_columns` (`error`) |
| AC-002 | `metric_id` is `not_null` and one of the three registered ids | BL-001 | `not_null` + `accepted_values` |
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
| AC-014 | Each current bed has one row per day from the facility's first census day to the last complete day; a location with no occupancy limit has none | BL-012 | unit test `ac_014_metric__inpatient_census_available_beds` |
| AC-016 | A current bed in a retired ward, and a retired bed in a current ward, have rows up to the day before the retirement and none from it; a ward retired, made current again and retired again is dated by the later retirement; a ward retired once and current now is not retired | BL-012, BL-013 | unit test `ac_016_metric__inpatient_census_bed_retirement` |
| AC-017 | A bed that is not current and has no logged change has rows up to the day before it was last updated | BL-017 | unit test `ac_016_metric__inpatient_census_bed_retirement` |
| AC-018 | A patient present at one snapshot time and moved before the next has a row in each ward at its time; a same-day stay between two times has no snapshot row and one `inpatient_census` row; an open stay has snapshot rows through the last complete day; `snapshot_time` is populated on `inpatient_census_snapshot` rows only | BL-016, BL-018 | unit test `ac_018_metric__inpatient_census_snapshots` + `expression_is_true` |
| AC-019 | With no snapshot times set there is no `inpatient_census_snapshot` row | BL-016 | unit tests `ac_010` to `ac_014`, which set none |
| AC-020 | A change to a location or location group is a row of its change-log base, timed in deployment-local time; a change logged after the record was flagged deleted, and a change to a deleted record, are not | BL-013 | unit tests `test_locations_change_logs_projection`, `test_location_groups_change_logs_projection` |
| AC-015 | The history of an encounter filtered out upstream yields no segment, so no census row | BL-002 | unit test `test_clinical__visit_detail_deleted_encounter_has_no_segment` |

## Registry entry

`inpatient_census`, `inpatient_available_bed` and `inpatient_census_snapshot` in
`documentations/metrics/inpatient.yml`: `kind: metric`, `unit: count`, `spec_path` pointing here.
`subject_grain` is `visit-day`, `location-day` and `visit-day-snapshot`. `disaggregations:
facility_id, location_id, location_group_id, location_group_name, is_bed`, plus `sex,
department_id` on the two patient ids, `is_same_day` on `inpatient_census` and `snapshot_time` on
`inpatient_census_snapshot`.

## Dependencies

| Ref | Layer | Role |
|---|---|---|
| `clinical__visit_detail` | `clinical/` | Encounter segments, their visit concept, dates, location and department (BL-002, BL-003, BL-009) |
| `clinical__person` | `clinical/` | Sex and date of birth (BL-010) |
| `locations` | `bases/` | Location group, facility, `max_occupancy`, `visibility_status` and last update (BL-008, BL-011, BL-012, BL-017) |
| `location_groups` | `bases/` | Location group name, `visibility_status` and last update (BL-008, BL-013, BL-017) |
| `locations_change_logs`, `location_groups_change_logs` | `bases/` | Each record's logged changes of `visibility_status` (BL-013) |
| `metric_definitions` | root | Registry; `metric_id` FK target (AC-003) |

The last complete day is the day before `get_current_date()`, which `test_current_date` pins.

## Consumers

| Consumer | Reads |
|---|---|
| Tupaia ward dashboards, through data tables in `tupaia-data-product` | Admitted patients per ward per day, or at a set time of day; bed occupancy per ward per day or month (BL-014) |

## Related

| Artefact | Relationship |
|---|---|
| `metric__inpatient_admission` | The admissions these days belong to; `subject_id` matches, and its `patient_days` is the per-stay sum of census rows |
| `metric__inpatient_transfer` | The moves between the wards a stay is counted in |
| `data-staging` `fct_encounter_census` | The predecessor census fact, which counts patients present at fixed clock times, as `inpatient_census_snapshot` does for the times a deployment sets |
| `data-staging` `fct_daily_active_encounters` | The predecessor occupancy fact, which counts an encounter of any type in every location it touched on a day, the discharge day included |

## Open questions

| ID | Question | Owner | Due |
|---|---|---|---|
| OQ-001 | Should a bed's first available day be dated too, from when its location or ward was created, so a ward opened later has no capacity before it opened? | bes-maui | before a deployment reports occupancy over a period it opened a ward in |
| OQ-002 | Should a change of `max_occupancy` be dated from the change log, as retirement is? | bes-maui | with OQ-001 |
