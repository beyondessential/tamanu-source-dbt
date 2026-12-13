# Report Spec: `vaccine-audit-line-list`

## Identity

| Field | Value |
|---|---|
| **Name** | `vaccine-audit-line-list` + `sensitive-<network>-vaccine-audit-line-list` |
| **Type** | Tamanu report, standard + sensitive pair in `models/reports/`, reading `ds__vaccinations` / `ds__sn_<network>_vaccinations` and `int__vaccine_status_changes` / `int__sn_<network>_vaccine_status_changes` |
| **Layer** | `report` |
| **Materialisation** | `view` |
| **Status** | `implemented` |
| **Owner** | Maui team |
| **Linear issue** | [MAUI-7088](https://linear.app/bes/issue/MAUI-7088/tamanu-reports-replace-repeated-filters-with-a-multi-select), [MAUI-7267](https://linear.app/bes/issue/MAUI-7267/show-who-changed-a-vaccination-record-and-when-in-the-vaccine-audit) |
| **Repo** | `tamanu-source-dbt` |
| **Created** | 2026-11-10 |

## Purpose

Lists the patients with a vaccination record recorded in error or marked historical, for auditing changes to vaccination records, with who changed each record, when, the status it left and the reason. The sensitive variant covers sensitive facilities only.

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
- **BL-004:** A record's modified-by and modification date are the user and logged time of the latest change-history entry that moved it into its current status, including the entry that created it in that status.
- **BL-005:** Change-history entries are ordered by logged time, record updated time and change id, and an entry's previous status is the status of the entry before it.
- **BL-006:** A record with no such entry shows `Not recorded` for modified by and modification date.
- **BL-007:** The report shows each record's previous status and the reason given for the change, each empty where the change history holds none.

## Acceptance criteria

| ID | Criterion | Implements | Test |
|---|---|---|---|
| AC-001 | With nothing selected every row in scope is returned | BL-001, BL-002 | `test_vaccine_audit_line_list_status_none`, `test_vaccine_audit_line_list_status_empty_list` |
| AC-002 | With one or two values selected only rows with those values are returned, in both variants | BL-001 | `test_vaccine_audit_line_list_status_one`, `test_vaccine_audit_line_list_status_two_selected`, `test_vaccine_audit_line_list_status_sensitive_one`, `test_vaccine_audit_line_list_status_sensitive_two` |
| AC-003 | The compiled SQL binds the filter through an array constructor | BL-002 | Inspect `dbt compile` output|
| AC-004 | A record's modified by, modification date, previous status and reason are those of its latest entry into its current status, and an edit that left the status alone is skipped | BL-004, BL-005, BL-007 | `test_int__vaccine_status_changes_transitions` |
| AC-005 | A record with no such entry shows `Not recorded` for modified by and date and nothing for previous status and reason | BL-006, BL-007 | `test_vaccine_audit_line_list_status_change_columns` |
