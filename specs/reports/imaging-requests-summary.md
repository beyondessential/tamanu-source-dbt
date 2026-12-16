# Report Spec: `imaging-requests-summary`

## Purpose

A daily count of imaging requests by facility, department and imaging type: how many were
requested, how many were still pending and how many were completed on each date of a range.
It shows a department's imaging workload and backlog day by day.

**Consumers:** the Tamanu reporting UI, standard and sensitive variants.

## Identity

| Field | Value |
|---|---|
| **Name** | `imaging-requests-summary` (and `sensitive-<network>-imaging-requests-summary`) |
| **Type** | Tamanu report over `ds__imaging_requests` |
| **Layer** | `report` |
| **Materialisation** | `view` |
| **Status** | `draft` |
| **Owner** | Maui team |
| **Linear issue** | [MAUI-7334](https://linear.app/bes/issue/MAUI-7334) |
| **Repo** | `tamanu-source-dbt` |
| **Created** | 2026-12-17 |
| **Last updated** | 2026-12-17 |

## Grain

One row per reporting date, facility, department and imaging type (BL-001).

## Inputs

| Reference | Columns used |
|---|---|
| `ds__imaging_requests` (or the network's partition of it) | `request_id`, `requested_datetime`, `completed_datetime`, `status_id`, `facility_id`, `facility`, `department_id`, `department`, `imaging_type_id`, `imaging_type` |

Parameters: `fromDate`, `toDate`, `facilityId`, `department`, `imagingType`.

## Output schema

| Column | Description |
|---|---|
| Reporting date | The date counted |
| Facility, Department, Imaging type | The group counted |
| Total requests | Requests made on the date (BL-006) |
| Pending requests | Requests made by the date and not yet completed (BL-007) |
| Completed requests | Requests completed on the date (BL-008) |

## Business logic

- **BL-001:** A row exists for each date from `fromDate` to `toDate` inclusive, and each facility, department and imaging type, that has at least one request open on that date.
- **BL-002:** A request is open on a date when it was requested on or before the date and was completed on or after it, or has not been completed.
- **BL-003:** Requests with status cancelled, deleted or entered in error are excluded, and so is a request with neither a department nor an imaging type.
- **BL-004:** A request's requested and completed dates are its requested and completed datetimes, as dates in the viewer's timezone.
- **BL-005:** A request's completed datetime is its earliest imaging result, and only a request with status completed has one, as `ds__imaging_requests` defines it.
- **BL-006:** Total requests on a date counts the open requests requested on that date.
- **BL-007:** Pending requests on a date counts the requests requested on or before the date and not completed by the end of it.
- **BL-008:** Completed requests on a date counts the requests completed on that date and requested on or before it.
- **BL-009:** `facilityId`, `department` and `imagingType` each restrict the requests to that value when set.
- **BL-010:** The three counts are computed from each group's counts of requests and completions per date, with running totals over the dates, and no request is paired with every date it is open.
- **BL-011:** Each sensitive network's variant reads its own partition of `ds__imaging_requests`.

## Acceptance criteria

| ID | Criterion | Implements | Test type |
|---|---|---|---|
| AC-001 | A request made on day 1 and completed on day 3 counts as total and pending on day 1, pending on day 2, and completed on day 3, where it is no longer pending | BL-002, BL-006, BL-007, BL-008 | Unit test `test_imaging_requests_summary_running_counts` |
| AC-002 | A request made before `fromDate` and never completed counts as pending on every date of the range and as total on none | BL-001, BL-007 | Unit test `test_imaging_requests_summary_open_before_range` |
| AC-003 | A cancelled request and a request with neither department nor imaging type are not counted | BL-003 | Unit test `test_imaging_requests_summary_exclusions` |
| AC-004 | The report returns the same rows as the form that pairs requests with dates, over one-day, two-week and three-month windows with `:timezone` unset, UTC+14 and UTC-11 | BL-001 to BL-010 | Row comparison (`except all`, both directions) on a deployment replica, recorded on the PR |
| AC-005 | No plan node produces a row per request per date | BL-010 | `EXPLAIN (ANALYZE)` on a deployment replica, recorded on the PR |

## Lineage

```
imaging_requests, imaging_results ──► ds__imaging_requests ──► imaging-requests-summary (+ sensitive)
```

## Open questions

| ID | Question | Owner | Due |
|---|---|---|---|
| OQ-001 | The report's notes describe pending as requests with a status of pending, but BL-007 counts every request not yet completed, in progress included. Which does the product owner want? Raise on the Linear card before the rewrite, so the rewrite stays row-identical either way | Maui team | before the BL-010 rewrite |

## Divergence from current code

| ID | Divergence | Resolution |
|---|---|---|
| DV-001 | The report joins each request to every date it is open and counts within each date, so a request left pending for months adds a row per day | Rewrite to BL-010 |
