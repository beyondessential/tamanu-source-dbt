# Report Spec: `vaccine-audit-line-list`

## Purpose

Lists the patients with a vaccination record recorded in error or marked historical, for auditing changes to vaccination records, with who changed each record, when, the status it left and the reason. The sensitive variant covers sensitive facilities only.

Only the change columns are numbered here; the rest of the report is described as built.

## Identity

| Field | Value |
|---|---|
| **Name** | `vaccine-audit-line-list` + `sensitive-vaccine-audit-line-list` |
| **Type** | Tamanu report, standard + sensitive pair in `models/reports/`, reading `ds__vaccinations` / `ds__sensitive_vaccinations` and `int__vaccine_status_changes` |
| **Layer** | `report` |
| **Materialisation** | `view` |
| **Status** | `implemented` |
| **Owner** | Maui team |
| **Linear issue** | [MAUI-7267](https://linear.app/bes/issue/MAUI-7267/show-who-changed-a-vaccination-record-and-when-in-the-vaccine-audit) |
| **Repo** | `tamanu-source-dbt` |
| **Created** | 2026-12-13 |

## Business logic

- **BL-001:** A record's modified-by and modification date are the user and logged time of the latest change-history entry that moved it into its current status, including the entry that created it in that status.
- **BL-002:** Change-history entries are ordered by logged time, record updated time and change id, and an entry's previous status is the status of the entry before it.
- **BL-003:** A record with no such entry shows `Not recorded` for modified by and modification date.
- **BL-004:** The report shows each record's previous status and the reason given for the change, each empty where the change history holds none.

## Acceptance criteria

| ID | Criterion | Implements | Test |
|---|---|---|---|
| AC-001 | A record's modified by, modification date, previous status and reason are those of its latest entry into its current status, and an edit that left the status alone is skipped | BL-001, BL-002, BL-004 | `test_int__vaccine_status_changes_transitions` |
| AC-002 | A record with no such entry shows `Not recorded` for modified by and date and nothing for previous status and reason, in both variants | BL-003, BL-004 | `test_vaccine_audit_line_list_status_change_columns`, `test_vaccine_audit_line_list_status_change_columns_sensitive` |

## Change log

| Date | Change |
|---|---|
| 2026-12-13 | Added the change-history columns (MAUI-7267) |
