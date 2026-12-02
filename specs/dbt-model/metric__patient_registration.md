# dbt Model Spec: `metric__patient_registration`

## Purpose

Counts patients registered in Tamanu. Feeds the patients measure in `ds__ehr_use_monthly` (BES IO 1.1 and IO 1.3).

Registered as `patient_registration` in `documentations/metrics/ehr_use.yml` (`kind: metric`, `unit: count`, `spec_path` this file). Part of the set listed in
[`ds__ehr_use_monthly.md`](ds__ehr_use_monthly.md).

## Identity

| Field | Value |
|---|---|
| **Name** | `metric__patient_registration` |
| **Type** | dbt model |
| **Layer** | `metric__` |
| **Materialisation** | env-aware: `table` on `analytics*`, `view` otherwise |
| **Status** | `implemented` |
| **Owner** | `bes-maui` |
| **Linear issue** | [MAUI-7255](https://linear.app/bes/issue/MAUI-7255) |
| **Repo** | `tamanu-source-dbt` |
| **Created** | 2026-11-30 |
| **Last updated** | 2026-11-30 |

## Grain

**One row per:** patient.

## Inputs

| Reference | Why we need it |
|---|---|
| `patients`, `patients_metadata` | Patients, and their creation time from the change log |
| `clinical__person` | Sex |

## Output schema

D5 standard columns: `metric_id` (`'patient_registration'`), `variant_id` (NULL), `subject_id`, `period_start` (date), `period_end` (NULL), `period_granularity` (`'day'`), `value_numeric` (1), `value_boolean` (NULL).

| Column | Type | Description | Tests |
|---|---|---|---|
| `facility_id` | varchar(255) | NULL: a patient has no registering facility [TBD: see MAUI-7255] |  |
| `sex` | varchar(255) | Patient's sex as recorded |  |
| `age_years` | integer | Age in whole years on `period_start`; NULL when the birth date is unknown (BL-004) |  |

## Business logic

- **BL-001:** Rows are patients; `subject_id` is the patient id.
- **BL-002:** `period_start` is the date of `patients_metadata.created_datetime` converted to `var("timezone")` (the metadata column is a `timestamptz`), as the legacy model and `metric__user_account` date a record's creation; a patient with no metadata row, because the deployment's change log never recorded it, is dated by `patients.created_datetime` instead.
- **BL-003:** `facility_id` is NULL [TBD: see MAUI-7255].
- **BL-004:** `sex` comes from `clinical__person.gender_source_value`; `age_years` is the age in whole years on `period_start`, from the `age_years` macro.
- **BL-005:** Classified `internal` (`sensitive-facility-partition.md` BL-020, BL-023). `patients` is not partitioned, so it covers every patient.

## Acceptance criteria

| ID | Criterion | Implements | Test type |
|---|---|---|---|
| AC-001 | `metric_id` is registered in `metric_definitions` | Purpose | `relationships` (error) |
| AC-002 | `subject_id` is unique | BL-001 | `unique` (error) |
| AC-003 | Row count equals `clinical__person` | BL-001 | `equal_rowcount` |
| AC-004 | A patient with no metadata row is dated by its own creation time | BL-002 | unit test |

## Change log

| Date | Author | Change |
|---|---|---|
| 2026-11-30 | bes-maui | Initial draft |
