# dbt Model Spec: `metric__lab_test` (canonical definition)

## Purpose

A count of laboratory tests placed, one row per test including each test inside a panel, so a
dashboard can show laboratory workload, and tests requested, published or cancelled each on their
own date. It is the test-level companion to `metric__lab_order`, which counts order lines (a
panel once): the two share their requests, request-level context, closing rule and setting
attribution, so they differ only in what a row is.

## Identity

| Field | Value |
|---|---|
| **Name** | `metric__lab_test` (1 registered indicator) |
| **Type** | dbt model (canonical definition) |
| **Layer** | `metrics` (D5 wide format, per-subject grain) |
| **Materialisation** | env-aware -- `table` on `analytics*`, `view` everywhere else |
| **Status** | `draft` |
| **Owner** | Maui team (`bes-maui`) |
| **Linear issue** | MAUI-7145 |
| **Repo** | `tamanu-source-dbt` |
| **Created** | 2026-11-29 |

## Definition sources

| Element | `definition_source` | Concept |
|---|---|---|
| `lab_test` | `BES` | A lab test placed on a Tamanu lab request -- no external body registers a lab test count indicator |

## Grain

**One row per `(metric_id, subject_id)`**, asserted by AC-001 at `error` severity. `subject_id` is
the `lab_tests` id. A request raised from a panel of three tests yields three rows, and a request
raised without a panel yields one row per test on it; a count of requests is a distinct count over `lab_request_id` (BL-008).

## Output schema

D5 wide format, plus disaggregations, measures and the request id.

| Column | Type | Notes |
|---|---|---|
| `metric_id` | text | Always `lab_test`. FK -> `metric_definitions.metric_id` (AC-003) |
| `variant_id` | text | NULL -- the standard definition |
| `subject_id` | varchar(255) | `lab_tests.id` (grain). `not_null` (AC-004) |
| `period_start` | timestamp | Request placed (BL-003) |
| `period_end` | timestamp | Request published or cancelled; NULL otherwise (BL-003) |
| `period_granularity` | text | Constant `'minute'` (AC-006) |
| `value_numeric` | numeric | Always `1` (BL-001, AC-009) |
| `value_boolean` | boolean | NULL |
| `facility_id` | varchar(255) | The resolved segment's own location's facility (BL-006) |
| `encounter_type` | varchar(255) | The resolved segment's own `encounter_type` (BL-006) |
| `visit_detail_concept_id` | integer | The resolved segment's OMOP Visit concept (BL-006) |
| `visit_detail_concept_name` | text | Its OMOP name (BL-006) |
| `sex` | varchar(255) | `clinical__person.gender_source_value` |
| `is_completed` | boolean | The request published (BL-002) |
| `request_status` | text | The request's status as recorded, `'Not recorded'` when absent (BL-002) |
| `cancellation_reason` | text | Why a cancelled request was cancelled, `'Not specified'` when absent (BL-002) |
| `department` | text | The resolved segment's department name, `'Not recorded'` when absent (BL-006) |
| `location_group_name` | text | The resolved segment's location group, `'Not recorded'` when absent (BL-006) |
| `lab_test_code` | text | Test type code (BL-004) |
| `lab_test` | text | Test type name (BL-004) |
| `lab_test_panel_code` | text | Code of the panel the test was ordered in, `'Not in a panel'` otherwise (BL-005) |
| `lab_test_panel` | text | Name of the panel the test was ordered in, `'Not in a panel'` otherwise (BL-005) |
| `lab_test_category` | text | The request's category, `'Not recorded'` when absent (BL-002) |
| `age_years` | integer | Age in whole years when the request was placed, a measure (BL-007) |
| `turnaround__minutes` | numeric | Minutes from request to publication (BL-002) |
| `lab_request_id` | varchar(255) | The test's request, for a distinct count of requests (BL-008). `not_null` (AC-013) |
| `request_to_collection__minutes` | numeric | Minutes from request to sample collection (BL-002) |
| `collection_to_published__minutes` | numeric | Minutes from sample collection to publication (BL-002) |
| `requested__hour` | integer | Local hour the request was placed, 0–23 (BL-010). `not_null` (AC-016) |
| `requested__is_weekend` | boolean | The request was placed on a Saturday or Sunday (BL-010). `not_null` (AC-016) |

## Business logic

- **BL-001 (membership):** every `lab_tests` row on a request that `int__lab_request_status_dates`
  keeps is one row with `value_numeric` 1, whether or not the test sits in a panel.

- **BL-002 (request-level columns):** `is_completed`, `request_status`, `cancellation_reason`,
  `lab_test_category` and the three turnarounds are the request's, from
  `int__lab_request_status_dates`, under `metric__lab_order` BL-005, BL-006, BL-008, BL-014,
  BL-016, BL-019 and BL-021.

- **BL-003 (period):** `period_start` is the request's `requested_datetime` and `period_end` its
  closing time under `metric__lab_order` BL-017, BL-018 and BL-021, so every test on a request shares
  both.

- **BL-004 (test identity):** `lab_test` and `lab_test_code` are the test type's name and code as
  recorded and ungrouped, the name falling back to the code and both to `'Not recorded'`.

- **BL-005 (panel):** `lab_test_panel` and `lab_test_panel_code` are the name and code of the
  panel the test's request was raised from (`lab_requests.lab_test_panel_request_id` through
  `lab_test_panel_requests` to `lab_test_panels`), `'Not in a panel'` for a test on a request
  raised without one and `'Not recorded'` where the panel does not resolve. In this Tamanu
  version a request holds at most one panel request and every test on it belongs to that panel,
  which is the same rule `metric__lab_order` BL-002 and BL-003 apply.

- **BL-006 (setting):** facility, `encounter_type`, OMOP Visit concept, department and location
  group come from the segment `visit_detail__active_segment` resolves at `requested_datetime`,
  joined as `metric__lab_order` BL-010 and BL-015 join it, and a test whose encounter resolves
  to no segment is excluded.

- **BL-007 (age):** `age_years` is the patient's age in whole years at `requested_datetime`, via
  the `age_years` macro, unbanded.

- **BL-008 (request id):** `lab_request_id` is the test's request, carried so a consumer counts
  requests with a distinct count over it, and is not a disaggregation.

- **BL-009 (sensitive test types are not filtered):** `lab_test_types.is_sensitive` is not
  applied, as in `metric__lab_order` BL-012.

- **BL-010 (time of placement):** `requested__hour` and `requested__is_weekend` are the request's
  local hour of placement, 0–23, and whether it was placed on a Saturday or Sunday, from
  `int__lab_request_status_dates` under `metric__lab_order` BL-022, so every test on a request
  shares them. Both are disaggregations; which hours count as out of hours is the consumer's
  banding, not this model's.

## Acceptance criteria

| ID | Criterion | Implements | Test |
|---|---|---|---|
| AC-001 | One row per `(metric_id, subject_id)` | grain | `ac_001_metric__lab_test_grain` (`error`) |
| AC-002 | `metric_id` is `not_null` and always `lab_test` | BL-001 | `not_null` + `accepted_values` |
| AC-003 | Every `metric_id` exists in `metric_definitions` | registry | `relationships` (`error`) |
| AC-004 | `subject_id` is `not_null` | grain | `not_null` |
| AC-005 | `period_start` is `not_null` | BL-003 | `not_null` |
| AC-006 | `period_granularity` is `not_null` and `'minute'` | BL-003 | `not_null` + `accepted_values` |
| AC-007 | `period_end`, where present, is at or after `period_start` -- **warns** on a request recorded as published or cancelled before it was placed | BL-003 | `dbt_expectations.expect_column_pair_values_A_to_be_greater_than_B` (warn) |
| AC-008 | `period_end` is populated if and only if the request is published or cancelled -- **warns** on a recording gap | BL-003 | `dbt_utils.expression_is_true` (warn) |
| AC-009 | `value_numeric` is `not_null` and `1` | BL-001 | `not_null` + `accepted_values` |
| AC-010 | `facility_id`, `encounter_type`, `visit_detail_concept_id`, `department`, `location_group_name` are `not_null` | BL-006 | `not_null` |
| AC-011 | `is_completed`, `request_status`, `cancellation_reason` are `not_null` | BL-002 | `not_null` |
| AC-012 | `lab_test`, `lab_test_code`, `lab_test_panel`, `lab_test_panel_code`, `lab_test_category` are `not_null` | BL-002, BL-004, BL-005 | `not_null` |
| AC-013 | `lab_request_id` is `not_null` | BL-008 | `not_null` |
| AC-014 | `request_to_collection__minutes` and `collection_to_published__minutes` are never negative | BL-002 | `dbt_utils.accepted_range` |
| AC-015 | Tests inside and outside a panel each yield a row naming their panel or `'Not in a panel'`; a published request's tests end at publication and a cancelled one's at its cancellation; a deleted request's tests do not surface; a missing panel reads `'Not recorded'`; setting follows the segment at the request; every test carries its request's hour and weekend flag | BL-001 to BL-008, BL-010 | unit test `ac_015_metric__lab_test_projection` |
| AC-016 | `requested__hour` is `not_null` and between 0 and 23; `requested__is_weekend` is `not_null` | BL-010 | `not_null` + `dbt_expectations.expect_column_values_to_be_between` |

The request-level rules this model reads -- membership, the cancellation time,
and the turnarounds -- are tested once, in `test_int__lab_request_status_dates_rules`
(`metric__lab_order` AC-019), and the hour and weekend flag in
`test_int__lab_request_status_dates_requested_hour` (`metric__lab_order` AC-022).

## Registry entry

`lab_test` in `documentations/metrics/lab.yml`: `kind: metric`, `unit: count`,
`subject_grain: lab_test`, `spec_path` pointing here. `disaggregations: facility_id,
encounter_type, visit_detail_concept_id, visit_detail_concept_name, sex, is_completed,
request_status, cancellation_reason, department, location_group_name, lab_test, lab_test_code,
lab_test_panel, lab_test_panel_code, lab_test_category, requested__hour,
requested__is_weekend`. `lab_request_id` is not a
disaggregation (BL-008). `lab_test`, `lab_test_code`, `lab_test_panel` and `lab_test_panel_code`
are allowlisted in `assert__metric_definitions__disaggregations`.

## Dependencies

| Ref | Layer | Role |
|---|---|---|
| `int__lab_request_status_dates` | `intermediate/` | Live requests with status, category, panel link, encounter, closing time and turnarounds (BL-001 to BL-003, BL-005) |
| `lab_tests` | `bases/` | The tests (BL-001) |
| `lab_test_types` | `bases/` | Test name and code (BL-004) |
| `lab_test_panel_requests` | `bases/` | The panel the request was raised from (BL-005) |
| `lab_test_panels` | `bases/` | Panel name and code (BL-005) |
| `reference_data` | `bases/` | Category name (BL-002) |
| `clinical__visit_detail`, `locations`, `location_groups`, `departments` | `clinical/`, `bases/` | The segment at the request and its facility, department and area (BL-006) |
| `clinical__person` | `clinical/` | Sex and birth date (BL-007) |
| `visit_detail__active_segment` | macro | The as-of segment resolution (BL-006) |
| `metric_definitions` | root | Registry; `metric_id` FK target (AC-003) |

## Consumers

| Consumer | Reads |
|---|---|
| Tupaia laboratory visuals, through a data table in `tupaia-data-product` | Tests requested on `period_start`; tests published on `period_end` where `is_completed`; tests cancelled on `period_end` where `request_status = 'cancelled'`; requests as a distinct count of `lab_request_id` |

## Related

| Artefact | Relationship |
|---|---|
| `metric__lab_order` | The same requests counted per order line (a panel once); owns the request-level clauses BL-002 and BL-003 defer to |
| `ds__lab_tests` | Report-layer test line list with PII -- different layer and consumer |

## Change log

| Date | Change |
|---|---|
| 2026-12-07 | BL-010: `requested__hour` and `requested__is_weekend` added as disaggregations, the request's local hour and weekend flag of placement, shared with `metric__lab_order` (its BL-022), so a card can count requests placed out of hours (MAUI-7145). New AC-016 |
| 2026-11-29 | Added: one row per lab test, panel tests included, with the request's closing time as `period_end`. On this version branch a test's panel is its request's panel, from Tamanu's one-panel-per-request structure (MAUI-7145) |
