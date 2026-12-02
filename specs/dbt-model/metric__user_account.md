# dbt Model Spec: `metric__user_account`

## Purpose

Counts Tamanu user accounts by when they were created. Feeds the users measure in `ds__ehr_use_monthly` (BES IO 1.1).

Registered as `user_account` in `documentations/metrics/user.yml` (`kind: metric`, `unit: count`, `spec_path` this file). Part of the set listed in
[`ds__ehr_use_monthly.md`](ds__ehr_use_monthly.md).

## Identity

| Field | Value |
|---|---|
| **Name** | `metric__user_account` |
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

**One row per:** user.

## Inputs

| Reference | Why we need it |
|---|---|
| `users`, `users_metadata` | Users and their creation time (`users` has no created column) |

## Output schema

D5 standard columns: `metric_id` (`'user_account'`), `variant_id` (NULL), `subject_id`, `period_start` (date), `period_end` (NULL), `period_granularity` (`'day'`), `value_numeric` (1), `value_boolean` (NULL).

| Column | Type | Description | Tests |
|---|---|---|---|
| `role_id` | varchar(255) | The user's role |  |
| `visibility_status` | varchar(255) | The user's visibility status |  |

## Business logic

- **BL-001:** Rows are users other than the system user; `subject_id` is the user id.
- **BL-002:** `period_start` is the date of `users_metadata.created_datetime` converted to `var("timezone")` (the metadata column is a `timestamptz`); a user with no metadata row, because the deployment's change log never recorded it, is dated by `users.created_datetime` instead.
- **BL-003:** No facility or sex: a user can access several facilities and has no recorded sex.
- **BL-004:** `role_id` and `visibility_status` are carried so a consumer can restrict to activated or non-admin users, as `metric__user_login` does.
- **BL-005:** Classified `internal` (`sensitive-facility-partition.md` BL-020, BL-023). `users` is not partitioned, so it covers every user.

## Acceptance criteria

| ID | Criterion | Implements | Test type |
|---|---|---|---|
| AC-001 | `metric_id` is registered in `metric_definitions` | Purpose | `relationships` (error) |
| AC-002 | `subject_id` is unique | BL-001 | `unique` (error) |
| AC-003 | The system user has no row | BL-001 | unit test |
| AC-004 | A user with no metadata row is dated by its own creation time | BL-002 | unit test |

## Change log

| Date | Author | Change |
|---|---|---|
| 2026-11-30 | bes-maui | Initial draft |
