# dbt Model Spec: `metric__note`

## Purpose

Counts notes recorded on encounters. Feeds the notes event type in `ds__ehr_use_monthly` (BES IO 1.1 and IO 1.3), replacing the notes branch of data-staging `ds__clinical_events`.

Registered as `note` in `documentations/metrics/ehr_use.yml` (`kind: metric`, `unit: count`, `spec_path` this file). Part of the set listed in
[`ds__ehr_use_monthly.md`](ds__ehr_use_monthly.md).

## Identity

| Field | Value |
|---|---|
| **Name** | `metric__note` |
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

**One row per:** note (an edited note counts once).

## Inputs

| Reference | Why we need it |
|---|---|
| `notes` | Notes and their revisions |
| `clinical__visit_occurrence`, `clinical__visit_detail`, `locations` | Patient and facility |
| `clinical__person` | Sex |

## Output schema

D5 standard columns: `metric_id` (`'note'`), `variant_id` (NULL), `subject_id`, `period_start` (date), `period_end` (NULL), `period_granularity` (`'day'`), `value_numeric` (1), `value_boolean` (NULL).

| Column | Type | Description | Tests |
|---|---|---|---|
| `facility_id` | varchar(255) | Facility (BL-003) | `not_null` |
| `sex` | varchar(255) | Patient's sex as recorded |  |
| `age_years` | integer | Age in whole years on `period_start`; NULL when the birth date is unknown (BL-004) |  |

## Business logic

- **BL-001:** Rows are notes whose `record_type` is `Encounter`.
- **BL-002:** An edited note counts once: the latest revision of each `coalesce(updated_note_id, id)` chain as ranked by the `notes__revision_rank` macro (`datetime`, then `created_datetime`, then `id`, all descending), dated by that revision's `datetime`. `subject_id` is the chain's original note id.
- **BL-003:** `facility_id` is the facility of the `clinical__visit_detail` segment active at the event time, resolved by `visit_detail__active_segment` as `metric__prescription` does (clamped to the encounter's first segment when the event predates every segment; excluded when the encounter has no segment).
- **BL-004:** `sex` comes from `clinical__person.gender_source_value`; `age_years` is the age in whole years on `period_start`, from the `age_years` macro.
- **BL-005:** Classified `internal`: reads the standard partition only (`sensitive-facility-partition.md` BL-020).

## Acceptance criteria

| ID | Criterion | Implements | Test type |
|---|---|---|---|
| AC-001 | `metric_id` is registered in `metric_definitions` | Purpose | `relationships` (error) |
| AC-002 | `subject_id` is unique | BL-002 | `unique` (error) |
| AC-003 | An edited note counts once | BL-002 | unit test |
| AC-004 | Notes on records other than encounters are excluded | BL-001 | unit test |
| AC-005 | `facility_id` is never NULL | BL-003 | `not_null` |

## Change log

| Date | Author | Change |
|---|---|---|
| 2026-11-30 | bes-maui | Initial draft |
