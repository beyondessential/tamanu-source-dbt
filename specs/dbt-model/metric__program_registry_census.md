# dbt Model Spec: `metric__program_registry_census` (canonical definition)

## Identity

| Field | Value |
|---|---|
| **Name** | `metric__program_registry_census` (1 registered indicator) |
| **Type** | dbt model (canonical definition) |
| **Layer** | `metrics` (D5 wide format, per-subject-month grain) |
| **Materialisation** | env-aware — `table` on `analytics*`, `view` everywhere else |
| **Status** | `draft` |
| **Owner** | Maui team |
| **Repo** | `tamanu-source-dbt` |
| **Created** | 2026-11-11 |
| **Last updated** | 2026-11-11 |

## Purpose

Make the registry **caseload** reportable: how many patients were on a registry at the end of
each month, and in which clinical status. `metric__program_registry_enrolment` is per enrolment
with the status held *now*, so it cannot show a status mix over time and answers "open on a date"
for one date per query. Its own data table README lists point-in-time caseload and status mix
over time as not covered.

Registry-agnostic, like the enrolment metric: the same rows serve an ARF/RHD register, an NCD
register, a hepatitis B register and an HIV register without a model per registry.

## Definition sources

| Source | Reference |
|---|---|
| Tamanu program registries | The deployment's registry configuration and the registration change log |
| BES | `program_registry_census` in `documentations/metrics/program_registry.yml` |

## Grain

One row per enrolment (`clinical__episode`) per complete calendar month, from the enrolment month
to the last complete month, **in which the registration was active at the month end**.

## Output schema

| Column | Type | Notes |
|---|---|---|
| `metric_id` | text | Constant `program_registry_census` |
| `variant_id` | text | NULL |
| `subject_id` | varchar | `clinical__episode.episode_id` |
| `period_start` / `period_end` | date | First and last day of the month |
| `period_granularity` | text | Constant `month` |
| `value_numeric` | numeric | Constant 1 |
| `value_boolean` | boolean | NULL |
| `registry_code` / `registry_name` | varchar | |
| `clinical_status_code` / `clinical_status` | varchar | Held at the month end; NULL where unset |
| `state_basis` | text | `change log`, `current state` or `carried back` |
| `is_new_enrolment` | boolean | True in the enrolment month |
| `months_since_enrolment` | integer | 0 in the enrolment month |
| `currently_at_type` / `currently_at_id` | text / varchar | Where the patient is followed now |
| `facility_id` | varchar | Registering facility |
| `sex` | varchar | |
| `age_years` | integer | At the month end, unbanded |

## Business logic

- **BL-001:** One row per enrolment per month, `value_numeric` 1. A sum within one month is a
  caseload; a sum across months is patient-months.
- **BL-002:** An enrolment's months run from its first month to the last complete month. The
  current, partial month is never emitted. `program_registry_census_spine_end` pins the horizon
  for backfills and tests.
- **BL-013:** No month before `program_registry_census_spine_start` (default `2000-01-01`) is
  emitted, so an enrolment with a mistyped early date starts at the spine start.
- **BL-003:** A row is emitted only where the registration status as at the month end is
  `active`. Read from the history, not the episode boundaries, so a registration removed and
  reactivated is absent for the months it was removed.
- **BL-004:** The state as at a month end is the latest `int__registration_status_history` entry
  logged before the next month began (ordered by `logged_at_utc`, then `change_number`). The
  clinical status is the one held then, not now.
- **BL-005:** A month before the first history entry takes the earliest recorded state (carry
  back). This covers enrolments created before Tamanu 2.33.0 and first changed after it.
- **BL-006:** `state_basis` records which of BL-004's logged change, the history's synthetic
  current-state row, or BL-005's carry-back supplied the state.
- **BL-007:** Consequence of BL-004/005: an enrolment removed before 2.33.0 with nothing logged
  since has only an inactive current-state row, so it is counted in no month. This undercounts
  the early months of long-running registries rather than counting removed patients forever.
- **BL-008:** Every registry is emitted, keyed by `registry_code`.
- **BL-009:** `is_new_enrolment` and `months_since_enrolment` derive from the enrolment datetime,
  so new enrolments and time on the registry read from the same rows.
- **BL-010:** `currently_at_id` is Tamanu's current value, applied to every month — Tamanu keeps
  no history of it outside the change log. `facility_id` is the registering facility.
- **BL-011:** `age_years` is age at the month end, unbanded.
- **BL-012:** `pii: true`, `classification: restricted`; no `data_table_*` meta, as for the
  enrolment metric (its BL-011, BL-013).

## Acceptance criteria

| ID | Criterion | Implements | Test type |
|---|---|---|---|
| AC-001 | `(metric_id, subject_id, period_start)` is unique | BL-001 | `unique_combination_of_columns`, error |
| AC-002 | `period_end` is the last day of `period_start`'s month | BL-002 | `expression_is_true` |
| AC-003 | `period_end < current_date` | BL-002 | `expression_is_true` |
| AC-004 | `months_since_enrolment >= 0` and is 0 exactly when `is_new_enrolment` | BL-009 | `expression_is_true` |
| AC-005..AC-014 | Column not-null / accepted-values / registered `metric_id` | BL-001..BL-010 | generic tests |
| UT-004 | An enrolment dated before the spine start has its first row in the spine start's month | BL-013 | unit test |
| UT-001 | Status mix reads the status held at each month end, not the current one | BL-004 | unit test |
| UT-002 | A removed-then-reactivated registration is absent for removed months | BL-003 | unit test |
| UT-003 | Months before the first logged change carry the earliest state back | BL-005 | unit test |

## Dependencies

`clinical__episode`, `int__registration_status_history`, `program_registry_clinical_statuses`,
`clinical__person`, `metric_definitions`.

## Consumers

`metric__program_registry_condition_census` (population), and Tupaia through
`tupaia-data-product` `tamanu/data_tables/program_registry_census__standard.yml`.

## Open questions

| ID | Question | Owner | Due |
|---|---|---|---|
| OQ-001 | Should BL-007's removed-before-2.33.0 enrolments be counted up to an estimated end (e.g. `updated_at`) instead of never? | Data Lead | before a second registry adopts it |
| OQ-002 | Weekly grain for registers reported weekly (a hepatitis B register) — a variant or a second model? | Data Lead | with hepatitis B migration |
| OQ-003 | `currently_at_id` history from the change log, so facility moves are dated? | Data Lead | — |

## Change log

| Date | Author | Change |
|---|---|---|
| 2026-11-11 | Maui team | Initial spec. Month-end census over the registration status history. |
| 2026-11-30 | Maui team | Generate months per enrolment and floor them at a spine start, so one mistyped enrolment date cannot stretch the spine for every registry. |
