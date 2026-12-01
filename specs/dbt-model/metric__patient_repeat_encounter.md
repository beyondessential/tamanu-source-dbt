# dbt Model Spec: `metric__patient_repeat_encounter`

## Purpose

Counts patients on the day they have their second clinical encounter, so a running total gives the patients with more than one. Feeds that measure in `ds__ehr_use_monthly` (BES IO 1.1).

Registered as `patient_repeat_encounter` in `documentations/metrics/ehr_use.yml` (`kind: metric`, `unit: count`, `spec_path` this file). Part of the set listed in
[`ds__ehr_use_monthly.md`](ds__ehr_use_monthly.md).

## Identity

| Field | Value |
|---|---|
| **Name** | `metric__patient_repeat_encounter` |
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

**One row per:** patient with at least two clinical encounters.

## Inputs

| Reference | Why we need it |
|---|---|
| `clinical__visit_occurrence`, `locations` | Encounters, type and facility |
| `clinical__person` | Sex |

## Output schema

D5 standard columns: `metric_id` (`'patient_repeat_encounter'`), `variant_id` (NULL), `subject_id`, `period_start` (date), `period_end` (NULL), `period_granularity` (`'day'`), `value_numeric` (1), `value_boolean` (NULL).

| Column | Type | Description | Tests |
|---|---|---|---|
| `facility_id` | varchar(255) | Facility of the second encounter | `not_null` |
| `sex` | varchar(255) | Patient's sex as recorded |  |
| `age_years` | integer | Age in whole years on `period_start`; NULL when the birth date is unknown (BL-004) |  |

## Business logic

- **BL-001:** A clinical encounter is one whose type is `admission`, `clinic`, `emergency`, `observation` or `triage`.
- **BL-002:** One row per patient, dated by the start of their second clinical encounter, ordered by start time then encounter id; `subject_id` is the patient id.
- **BL-003:** `facility_id` is the facility of that second encounter's location, as `metric__encounter` attributes it.
- **BL-004:** `sex` comes from `clinical__person.gender_source_value`; `age_years` is the age in whole years on `period_start`, from the `age_years` macro.
- **BL-005:** Classified `internal`: reads the standard partition only (`sensitive-facility-partition.md` BL-020).

## Acceptance criteria

| ID | Criterion | Implements | Test type |
|---|---|---|---|
| AC-001 | `metric_id` is registered in `metric_definitions` | Purpose | `relationships` (error) |
| AC-002 | `subject_id` is unique | BL-002 | `unique` (error) |
| AC-003 | A patient with one clinical encounter has no row | BL-002 | unit test |
| AC-004 | Encounters of other types are not counted | BL-001 | unit test |

## Change log

| Date | Author | Change |
|---|---|---|
| 2026-11-30 | bes-maui | Initial draft |
