# dbt Model Spec: `metric__program_registry_status_change`

## Purpose

Counts changes of clinical status on a patient's program registration. Feeds the registry status changes event type in `ds__ehr_use_monthly` (BES IO 1.1 and IO 1.3).

Registered as `program_registry_status_change` in `documentations/metrics/program_registry.yml` (`kind: metric`, `unit: count`, `spec_path` this file). Part of the set listed in
[`ds__ehr_use_monthly.md`](ds__ehr_use_monthly.md).

## Identity

| Field | Value |
|---|---|
| **Name** | `metric__program_registry_status_change` |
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

**One row per:** change-log version of a program registration that changes its clinical status.

## Inputs

| Reference | Why we need it |
|---|---|
| `patient_program_registrations_change_logs` | Registration versions |
| `patient_program_registrations`, `program_registries` | Exclude changes on deleted registrations and registries |
| `clinical__person` | Sex |

## Output schema

D5 standard columns: `metric_id` (`'program_registry_status_change'`), `variant_id` (NULL), `subject_id`, `period_start` (date), `period_end` (NULL), `period_granularity` (`'day'`), `value_numeric` (1), `value_boolean` (NULL).

| Column | Type | Description | Tests |
|---|---|---|---|
| `program_registry_id` | varchar(255) | The registry | `not_null` |
| `facility_id` | varchar(255) | The version's facility; NULL when followed at a village (BL-003) |  |
| `sex` | varchar(255) | Patient's sex as recorded |  |
| `age_years` | integer | Age in whole years on `period_start`; NULL when the birth date is unknown (BL-004) |  |

## Business logic

- **BL-001:** A version counts when its `clinical_status_id` differs from the previous version of the same registration (ordered by `logged_at_utc`, `record_updated_at_utc`, `changelog_id`, as `int__registration_status_history` does, since local time repeats an hour at a daylight-saving change); the first version never counts, since it is the enrolment `metric__program_registry_enrolment` already counts. Versions of registrations or registries that are now deleted are excluded. A version whose registration status is `recordedInError` is kept.
- **BL-002:** `period_start` is the version's `logged_at` date in deployment-local time; `subject_id` is the `changelog_id`.
- **BL-003:** `facility_id` is the version's `facility_id`; NULL for a registration followed at a village.
- **BL-004:** `sex` comes from `clinical__person.gender_source_value`; `age_years` is the age in whole years on `period_start`, from the `age_years` macro.
- **BL-005:** Classified `internal`: reads the standard partition only (`sensitive-facility-partition.md` BL-020).

## Acceptance criteria

| ID | Criterion | Implements | Test type |
|---|---|---|---|
| AC-001 | `metric_id` is registered in `metric_definitions` | Purpose | `relationships` (error) |
| AC-002 | `subject_id` is unique | BL-002 | `unique` (error) |
| AC-003 | A version with an unchanged status adds no row | BL-001 | unit test |
| AC-004 | A first version adds no row, with or without a status | BL-001 | unit test |

## Change log

| Date | Author | Change |
|---|---|---|
| 2026-11-30 | bes-maui | Initial draft |
