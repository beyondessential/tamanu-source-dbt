# Report Spec: `vaccine-audit-line-list`

## Identity

| Field | Value |
|---|---|
| **Name** | `vaccine-audit-line-list` + `sensitive-<network>-vaccine-audit-line-list` |
| **Type** | Tamanu report, standard + sensitive pair in `models/reports/`, reading `ds__vaccinations` / `ds__sn_<network>_vaccinations` and calling `vaccine_status_changes_core()`, which `int__vaccine_status_changes` / `int__sn_<network>_vaccine_status_changes` also call without a filter |
| **Layer** | `report` |
| **Materialisation** | `view` |
| **Status** | `implemented` |
| **Owner** | Maui team |
| **Linear issue** | [MAUI-7088](https://linear.app/bes/issue/MAUI-7088/tamanu-reports-replace-repeated-filters-with-a-multi-select), [MAUI-7267](https://linear.app/bes/issue/MAUI-7267/show-who-changed-a-vaccination-record-and-when-in-the-vaccine-audit) |
| **Repo** | `tamanu-source-dbt` |
| **Created** | 2026-11-10 |

## Purpose

Lists each change of a vaccination record's status, for auditing changes to vaccination records: one row per change, with who made it, when, and the status it left and entered. It covers records now recorded in error or marked historical. The sensitive variant covers sensitive facilities only.

The status filter and the change columns are numbered here; the rest of the report is described as built.

## Inputs

### Parameters

| Name | Field | Label |
|---|---|---|
| `facilityId` | `ParameterSuggesterSelectField`, `facility`, multi-select | Facility |
| `villageId` | `VillageField` | Village |
| `category` | `VaccineCategoryField` | Category |
| `vaccine` | `VaccineField` | Vaccine |
| `status` | `ParameterMultiselectField` | Status |
plus the date range.

## Business logic

- **BL-001:** The status filter is a multi-select that returns a row when its vaccination record's status is any of the selected values, and every row when none is selected. The options are `Recorded in error`, `Historical`.
- **BL-002:** The selection reaches SQL as a list that is empty when nothing is selected, so the filter goes through an array constructor, which stays valid when empty.
- **BL-003:** The report covers only vaccination records whose status is `Recorded in error` or `Historical`, and the status filter's option values are those dataset values.
- **BL-004:** The report has one row per status change of a vaccination record in scope, a change-history entry whose status differs from the entry before it, including the first entry, which has no previous status.
- **BL-005:** Change-history entries are ordered by logged time, record updated time and change id, and an entry's previous status is the status of the entry before it.
- **BL-006:** The change number counts a record's status changes from 1 in the order of BL-005.
- **BL-007:** Each row shows the user and logged time of the change, the status the record left and the status it entered.
- **BL-008:** The date range bounds the vaccination date, and every status change of a vaccination in range is listed whenever it was made.
- **BL-009:** The change history is read only for the vaccinations in the report's status scope and date range, in full, before the previous status of any entry is worked out, and the report applies the same bounds to its own rows.

## Acceptance criteria

| ID | Criterion | Implements | Test |
|---|---|---|---|
| AC-001 | With nothing selected every row in scope is returned | BL-001, BL-002 | `test_vaccine_audit_line_list_status_none`, `test_vaccine_audit_line_list_status_empty_list` |
| AC-002 | With one or two values selected only rows with those values are returned, in both variants | BL-001 | `test_vaccine_audit_line_list_status_one`, `test_vaccine_audit_line_list_status_two_selected`, `test_vaccine_audit_line_list_status_sensitive_one`, `test_vaccine_audit_line_list_status_sensitive_two` |
| AC-003 | The compiled SQL binds the filter through an array constructor | BL-002 | Inspect `dbt compile` output|
| AC-004 | A record's status changes each get a row with their number, user, time, previous status and status after the change, and an edit that left the status alone gets none | BL-004, BL-005, BL-006, BL-007 | `test_int__vaccine_status_changes_transitions` |
| AC-005 | The report shows one row per change with the change columns | BL-004, BL-007 | `test_vaccine_audit_line_list_status_change_columns` |
| AC-006 | A vaccination dated inside the range has all its changes listed with their correct previous status, including ones made outside the range, and one dated outside the range has none | BL-008, BL-009 | `test_vaccine_audit_line_list_change_date_range` |

## Change log

| Date | Author | Change |
|---|---|---|
| 2026-11-10 | Maui team | Retrospective spec, written with MAUI-7088, which made the status filter a multi-select. |
| 2026-11-24 | Maui team | The sensitive side is generated per sensitive network, and the macro argument `is_sensitive` is `network` (`specs/dbt-model/sensitive-facility-partition.md`). |
