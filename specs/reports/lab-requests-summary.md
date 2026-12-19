# Report Spec: `lab-requests-summary`

## Purpose

A daily count of lab requests by facility, department and lab test category: how many were
requested, how many were waiting for results and how many were published on each date of a
range. It shows a laboratory's workload and backlog day by day.

**Consumers:** the Tamanu reporting UI.

## Identity

| Field | Value |
|---|---|
| **Name** | `lab-requests-summary` |
| **Type** | Tamanu report over `int__lab_requests_history` |
| **Layer** | `report` |
| **Materialisation** | `view` |
| **Status** | `implemented` |
| **Owner** | Maui team |
| **Linear issue** | [MAUI-7334](https://linear.app/bes/issue/MAUI-7334) |
| **Repo** | `tamanu-source-dbt` |
| **Created** | 2026-12-17 |
| **Last updated** | 2026-12-19 |

## Grain

One row per reporting date, facility, department and lab test category (BL-001).

## Inputs

| Reference | Columns used |
|---|---|
| `int__lab_requests_history` | `request_id`, `requested_date`, `status`, `status_start_date`, `status_end_date`, `facility_id`, `facility`, `department_id`, `department`, `lab_test_category_id`, `lab_test_category` |

Parameters: `fromDate`, `toDate`, `facilityId`, `departmentId`, `labTestCategoryId`.

## Output schema

| Column | Description |
|---|---|
| Reporting date | The date counted |
| Facility, Department, Lab test category | The group counted |
| New | Requests made on the date (BL-005) |
| Results pending | Requests whose status on the date is results pending (BL-006) |
| Published | Requests published on the date (BL-007) |

## Business logic

- **BL-001:** A row exists for each date from `fromDate` to `toDate` inclusive, and each facility, department and lab test category, where at least one of the three counts is above zero.
- **BL-002:** Each request carries a status history from `int__lab_requests_history`, where a status is in force from the date it was set to the day before the next status was set, or to that same day when the next status was set on it, and the latest status is in force until today.
- **BL-003:** A published status is in force on the date it was set only.
- **BL-004:** Requests with status deleted, cancelled or entered in error are excluded, as `int__lab_requests_history` defines them.
- **BL-005:** New on a date counts the requests made on that date that have a status in force on it.
- **BL-006:** Results pending on a date counts the requests whose results pending status is in force on it.
- **BL-007:** Published on a date counts the requests whose published status is in force on it.
- **BL-008:** `facilityId`, `departmentId` and `labTestCategoryId` each restrict the requests to that value when set.
- **BL-009:** The counts are computed from each group's counts of status starts and ends per date, with running totals over the dates, and no status is paired with every date it is in force.
- **BL-010:** Rows are ordered by date, facility, department and lab test category.
- **BL-011:** Status logs set at the same time are taken in the order of the lab workflow (sample not collected, reception pending, results pending, interim results, to be verified, verified, published, rejected, invalidated, then any other status), then by log id.
- **BL-012:** Consecutive logs of the same status form one status period, set when the first of them was set.
- **BL-013:** A request that returns to a status keeps each period of it, a later period starts no earlier than the day after the previous period of that status ends, and a period left with no dates is dropped.

## Acceptance criteria

| ID | Criterion | Implements | Test type |
|---|---|---|---|
| AC-001 | A request made on day 1, results pending from day 2 and published on day 4 counts as new on day 1, results pending on days 2 and 3, and published on day 4 | BL-002, BL-003, BL-005, BL-006, BL-007 | Unit test `test_lab_requests_summary_running_counts` |
| AC-002 | A request still results pending counts as results pending on every date of the range from its status date, and a date with no new, pending or published request has no row | BL-001, BL-002, BL-006 | Unit test `test_lab_requests_summary_open_status` |
| AC-003 | The report returns the same rows as a query that pairs each status with every date it is in force, over one-day, two-week and three-month windows | BL-001 to BL-009 | Row comparison (`except all`, both directions) on a deployment replica, recorded on the PR |
| AC-004 | No plan node produces a row per status per date | BL-009 | `EXPLAIN (ANALYZE)` on a deployment replica, recorded on the PR |
| AC-005 | With a facility and a lab test category set, only requests at that facility and in that category are counted | BL-008 | Unit test `test_lab_requests_summary_filters` |
| AC-006 | Logs set at the same time follow the workflow order, a status logged twice in a row is one period from its first log, a return to a status keeps its own period and starts no earlier than the day after the previous one ends, and a request with no logs takes its own status | BL-002, BL-003, BL-004, BL-011, BL-012, BL-013 | Unit test `test_int__lab_requests_history_periods` |

## Lineage

```
lab_requests, lab_request_logs ──► int__lab_requests_history ──► lab-requests-summary
```

## Open questions

| ID | Question | Owner | Due |
|---|---|---|---|
| OQ-001 | Dates here are the stored datetimes cast to dates, without the viewer's timezone the other reports apply. Should the report convert them, as a separate change after the BL-009 rewrite? | Maui team | after the BL-009 rewrite |
