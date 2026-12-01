# dbt Model Spec: `metric__referral`

## Purpose

Counts referrals and whether each was completed. Feeds the referrals and referrals completed measures in `ds__ehr_use_monthly` (BES IO 1.1 and IO 1.3).

Registered as `referral` in `documentations/metrics/ehr_use.yml` (`kind: metric`, `unit: count`, `spec_path` this file). Part of the set listed in
[`ds__ehr_use_monthly.md`](ds__ehr_use_monthly.md).

## Identity

| Field | Value |
|---|---|
| **Name** | `metric__referral` |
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

**One row per:** referral.

## Inputs

| Reference | Why we need it |
|---|---|
| `referrals` | Referrals and status |
| `survey_responses` | Referral date |
| `clinical__visit_occurrence`, `clinical__visit_detail`, `locations` | Patient and facility |
| `clinical__person` | Sex |

## Output schema

D5 standard columns: `metric_id` (`'referral'`), `variant_id` (NULL), `subject_id`, `period_start` (date), `period_end` (NULL), `period_granularity` (`'day'`), `value_numeric` (1), `value_boolean` (NULL).

| Column | Type | Description | Tests |
|---|---|---|---|
| `referral_status` | varchar(255) | The referral's status as recorded | `not_null` |
| `is_completed` | boolean | Status is `completed` | `not_null` |
| `facility_id` | varchar(255) | Facility of the initiating encounter (BL-003) | `not_null` |
| `sex` | varchar(255) | Patient's sex as recorded |  |
| `age_years` | integer | Age in whole years on `period_start`; NULL when the birth date is unknown (BL-004) |  |

## Business logic

- **BL-001:** Rows are referrals with an initiating encounter; `subject_id` is the referral id.
- **BL-002:** `period_start` is the date of the referral's survey response `end_datetime`; a referral with no survey response or no `end_datetime` is excluded.
- **BL-003:** `facility_id` is the facility of the `clinical__visit_detail` segment active at the event time, resolved by `visit_detail__active_segment` as `metric__prescription` does (clamped to the encounter's first segment when the event predates every segment; excluded when the encounter has no segment), for the initiating encounter at the referral date.
- **BL-004:** `is_completed` is true when the status is `completed`; `sex` comes from `clinical__person.gender_source_value`; `age_years` is the age in whole years on `period_start`, from the `age_years` macro.
- **BL-005:** Classified `internal`: reads the standard partition only (`sensitive-facility-partition.md` BL-020).

## Acceptance criteria

| ID | Criterion | Implements | Test type |
|---|---|---|---|
| AC-001 | `metric_id` is registered in `metric_definitions` | Purpose | `relationships` (error) |
| AC-002 | `subject_id` is unique | BL-001 | `unique` (error) |
| AC-003 | `is_completed` matches the status | BL-004 | unit test |
| AC-004 | `facility_id` and `period_start` are never NULL | BL-002, BL-003 | `not_null` |

## Change log

| Date | Author | Change |
|---|---|---|
| 2026-11-30 | bes-maui | Initial draft |
