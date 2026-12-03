# dbt Model Spec: `metric__encounter_document`

## Purpose

Counts documents, letters and uploads alike, attached to an encounter. A document attached to the patient alone is not counted, as in the old BES model. Feeds the documents event type in `ds__ehr_use_monthly` (BES IO 1.1 and IO 1.3).

Registered as `encounter_document` in `documentations/metrics/ehr_use.yml` (`kind: metric`, `unit: count`, `spec_path` this file). Part of the set listed in
[`ds__ehr_use_monthly.md`](ds__ehr_use_monthly.md).

## Identity

| Field | Value |
|---|---|
| **Name** | `metric__encounter_document` |
| **Type** | dbt model |
| **Layer** | `metric__` |
| **Materialisation** | env-aware: `table` on `analytics*`, `view` otherwise |
| **Status** | `implemented` |
| **Owner** | `bes-maui` |
| **Linear issue** | [MAUI-7255](https://linear.app/bes/issue/MAUI-7255) |
| **Repo** | `tamanu-source-dbt` |
| **Created** | 2026-11-30 |
| **Last updated** | 2026-12-03 |

## Grain

**One row per:** document metadata record.

## Inputs

| Reference | Why we need it |
|---|---|
| `document_metadata` | Documents attached to an encounter |
| `clinical__visit_detail`, `locations` | Encounter patient and facility |
| `clinical__person` | Sex |

## Output schema

D5 standard columns: `metric_id` (`'encounter_document'`), `variant_id` (NULL), `subject_id`, `period_start` (date), `period_end` (NULL), `period_granularity` (`'day'`), `value_numeric` (1), `value_boolean` (NULL).

| Column | Type | Description | Tests |
|---|---|---|---|
| `facility_id` | varchar(255) | Facility (BL-003) |  |
| `sex` | varchar(255) | Patient's sex as recorded |  |
| `age_years` | integer | Age in whole years on `period_start`; NULL when the birth date is unknown (BL-004) |  |

## Business logic

- **BL-001:** Rows are document metadata records attached to an encounter (`encounter_id` is not NULL); the patient is the encounter's patient. A document attached to the patient alone is not counted.
- **BL-002:** `period_start` is the record's `created_datetime` date; `subject_id` is the record id.
- **BL-003:** `facility_id` is the facility of the `clinical__visit_detail` segment active at the event time, resolved by `visit_detail__active_segment` as `metric__prescription` does (clamped to the encounter's first segment when the event predates every segment; excluded when the encounter has no segment).
- **BL-004:** `sex` comes from `clinical__person.gender_source_value`; `age_years` is the age in whole years on `period_start`, from the `age_years` macro.
- **BL-005:** Classified `internal`: reads the standard partition only (`sensitive-facility-partition.md` BL-020).

## Acceptance criteria

| ID | Criterion | Implements | Test type |
|---|---|---|---|
| AC-001 | `metric_id` is registered in `metric_definitions` | Purpose | `relationships` (error) |
| AC-002 | `subject_id` is unique | BL-002 | `unique` (error) |
| AC-003 | A document on an encounter takes the encounter's patient | BL-001 | unit test |
| AC-004 | Every document whose encounter resolves to a segment has a row | BL-001, BL-003 | logical integrity |
| AC-005 | A document attached to the patient alone has no row; a document on an encounter with no segment has no row | BL-001, BL-003 | unit test |

## Change log

| Date | Author | Change |
|---|---|---|
| 2026-11-30 | bes-maui | Initial draft |
| 2026-12-03 | bes-maui | Renamed from `metric__document`; counts only documents attached to an encounter, as the old BES model did (BL-001, AC-005) |
