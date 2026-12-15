# Report Spec: `vaccine-audit-line-list`

## Purpose

Lists each change of a vaccination record's status, for auditing changes to vaccination records: one row per change, with who made it, when, and the status it left and entered. It covers records now recorded in error or marked historical. The sensitive variant covers sensitive facilities only.

Only the change columns are numbered here; the rest of the report is described as built.

## Identity

| Field | Value |
|---|---|
| **Name** | `vaccine-audit-line-list` + `sensitive-vaccine-audit-line-list` |
| **Type** | Tamanu report, standard + sensitive pair in `models/reports/`, reading `ds__vaccinations` / `ds__sensitive_vaccinations` and calling `vaccine_status_changes_core()`, which `int__vaccine_status_changes` also calls without a filter |
| **Layer** | `report` |
| **Materialisation** | `view` |
| **Status** | `implemented` |
| **Owner** | Maui team |
| **Linear issue** | [MAUI-7267](https://linear.app/bes/issue/MAUI-7267/show-who-changed-a-vaccination-record-and-when-in-the-vaccine-audit) |
| **Repo** | `tamanu-source-dbt` |
| **Created** | 2026-12-13 |

## Business logic

- **BL-001:** The report has one row per status change of a vaccination record in scope, a change-history entry whose status differs from the entry before it, including the first entry, which has no previous status.
- **BL-002:** Change-history entries are ordered by logged time and record updated time in UTC, then change id, and an entry's previous status is the status of the entry before it.
- **BL-003:** The change number counts a record's status changes from 1 in the order of BL-002.
- **BL-004:** Each row shows the user and logged time of the change, the status the record left and the status it entered.
- **BL-005:** The date range bounds the vaccination date, and every status change of a vaccination in range is listed whenever it was made.
- **BL-006:** The change history is read only for the vaccinations in the report's status scope and date range, in full, before the previous status of any entry is worked out, and the report applies the same bounds to its own rows.

## Acceptance criteria

| ID | Criterion | Implements | Test |
|---|---|---|---|
| AC-001 | A record's status changes each get a row with their number, user, time, previous status and status after the change, and an edit that left the status alone gets none | BL-001, BL-002, BL-003, BL-004 | `test_int__vaccine_status_changes_transitions` |
| AC-002 | The report shows one row per change with the change columns, in both variants | BL-001, BL-004 | `test_vaccine_audit_line_list_status_change_columns`, `test_vaccine_audit_line_list_status_change_columns_sensitive` |
| AC-003 | A vaccination dated inside the range has all its changes listed with their correct previous status, including ones made outside the range, and one dated outside the range has none | BL-005, BL-006 | `test_vaccine_audit_line_list_change_date_range` |

## Change log

| Date | Change |
|---|---|
| 2026-12-13 | Added the change-history columns (MAUI-7267) |
