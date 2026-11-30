# dbt Model Spec: `metric__program_registry_condition_census` (canonical definition)

## Identity

| Field | Value |
|---|---|
| **Name** | `metric__program_registry_condition_census` (1 registered indicator) |
| **Type** | dbt model (canonical definition) |
| **Layer** | `metrics` (D5 wide format, per-subject-month grain) |
| **Materialisation** | env-aware — `table` on `analytics*`, `view` everywhere else |
| **Status** | `draft` |
| **Owner** | Maui team |
| **Repo** | `tamanu-source-dbt` |
| **Created** | 2026-11-11 |
| **Last updated** | 2026-11-11 |

## Purpose

Report the clinical split a registry carries in its condition list — for an ARF/RHD registry:
ARF vs RHD, mild / moderate / severe, suspected / newly diagnosed / recurrent — over the patients
on the registry at each month end. The condition is emitted as a disaggregation, so any registry
is reportable from one model rather than a column per condition in a deployment's own models.

## Grain

One row per registration condition per complete month in which the condition was held at the
month end on an enrolment counted in `metric__program_registry_census` that month.

## Output schema

As `metric__program_registry_census` (period, registry, currently-at, facility, sex, age), with
`subject_id` the registration condition id, plus `episode_id`, `condition_code` / `condition`,
`condition_category_code` / `condition_category` and `category_basis`.

## Business logic

- **BL-001:** One row per registration condition per month, `value_numeric` 1.
- **BL-002:** The population is read from `metric__program_registry_census`, so the two metrics
  cannot disagree about who was on the registry in a month.
- **BL-003:** Held at a month end: recorded before the next month began and not deleted by then.
- **BL-004:** The category as at the month end comes from the condition change log; failing a
  logged change by then, the earliest logged category is carried back; with no log at all, the
  current category.
- **BL-005:** The condition is a disaggregation (`condition_code`), never a column. The
  condition definition is required (inner join).
- **BL-006:** `episode_id` is carried so a consumer counts distinct patients across conditions.
- **BL-007:** Rows whose category as at the month end is `disproven`, `resolved` or
  `recordedInError` (Tamanu's fixed codes, `constants/programRegistry.ts`) are excluded.
  Registry-defined categories are kept.
- **BL-008:** Demographics and location are the census row's, so they match it.
- **BL-009:** `pii: true`, `classification: restricted`; no `data_table_*` meta.

## Acceptance criteria

| ID | Criterion | Implements | Test type |
|---|---|---|---|
| AC-001 | `(metric_id, subject_id, period_start)` is unique | BL-001 | `unique_combination_of_columns`, error |
| AC-002 | `period_end` is the last day of the month | BL-002 | `expression_is_true` |
| AC-003..AC-011 | Column not-null / accepted-values / registered `metric_id` | BL-001..BL-006 | generic tests |
| AC-012 | No excluded category appears | BL-007 | `not_accepted_values` |
| AC-013 | `category_basis` values | BL-004 | `accepted_values` |
| UT-001 | A condition resolved mid-year is held before and absent after | BL-004, BL-007 | unit test |

## Dependencies

`metric__program_registry_census`, `patient_program_registration_conditions`,
`patient_program_registration_conditions_change_logs`, `program_registry_conditions`,
`program_registry_condition_categories`, `metric_definitions`.

## Open questions

| ID | Question | Owner | Due |
|---|---|---|---|
| OQ-001 | Registries that encode several axes in one condition list (RHD: diagnosis, severity, case type) need a grouping for presentation. Configure in the data table, or add a condition-group column from a seed? | Data Lead | before RHD dashboard |

## Change log

| Date | Author | Change |
|---|---|---|
| 2026-11-11 | Maui team | Initial spec. |
