# dbt Model Spec: `metric__lab_order` (canonical definition)

## Identity

| Field | Value |
|---|---|
| **Name** | `metric__lab_order` (1 registered indicator) |
| **Type** | dbt model (canonical definition) |
| **Layer** | `metrics` (D5 wide format, per-subject grain) |
| **Materialisation** | env-aware -- `table` on `analytics*`, `view` everywhere else |
| **Status** | `draft` |
| **Owner** | Maui team |
| **Repo** | `tamanu-source-dbt` |
| **Linear issue** | MAUI-6837, MAUI-7145 |
| **Created** | 2026-09-23 |

Canonical definition for `lab_order`: one row per lab request raised from a panel, labelled
with the panel however many tests it holds, and one row per lab test on a request raised
without one, each running from its request being placed to the request being published or
cancelled. The generic counterpart to `metric__ed_lab_order`, carrying the segment's OMOP
Visit concept rather than scoping to a single setting. **No outpatient or inpatient siblings** -- see BL-001.

## Purpose

Laboratory ordering activity, one row per order line.

| `metric_id` | Unit | Measures |
|---|---|---|
| `lab_order` | count | Lab order lines placed (always 1 per row) |

**The panel rule.** A request raised from a panel is one order line labelled with the panel,
however many tests it holds -- a Full Blood Count is one order, not three. A request raised
without a panel is one order line per test on it. Decision (Juliana, 2026-09-30), matching
`metric__ed_lab_order`.

**What this grain costs.** A row can cover several tests, so three things the per-test
predecessor carried are no longer expressible and are deliberately absent:

- **The result.** A panel has many tests and so many results; there is no single value for the
  row. `clinical__measurement` is not joined at all.
- **Positivity.** It was a classification over the result, so it goes with it.
- **Turnaround from the test's own completion.** Completion is per test; at order-line grain
  the only completion a row can carry is the request's publication (BL-006).

A consumer counting tests reads `metric__lab_test`, which shares this model's requests,
context and closing rule at test grain; neither carries results or positivity.

**Who reads it.** The Tupaia laboratory dashboard, via a data table over this view in
`tupaia-data-product`. Not yet built as of this spec.

## Definition sources

| Element | Source | Code | Concept |
|---|---|---|---|
| `metric_id` | BES | n/a | A count of lab order lines placed -- no external body registers a lab ordering indicator |

No AIHW METeOR element is registered. AIHW's pathology reporting is built on Medicare
Benefits Schedule item counts, which do not carry an unfulfilled order, so
requested-versus-completed cannot be anchored to it. This is a
BES composition over Tamanu's own `lab_requests`/`lab_tests` objects,
`definition_source: BES`, the same status `metric__encounter_diagnosis` and
`metric__imaging_request` carry. Pending alignment with the deploying country's national
HMIS definition.

## Grain

**One row per `(metric_id, subject_id)`.** Asserted at `error` severity -- a duplicate would
double-count an order in any consumer that sums `value_numeric`, and would also catch an id
appearing in both branches of the union.

`subject_id` is the `lab_requests` id on a panel line and the `lab_tests` id on a single-test
line. The two id spaces are disjoint, so it is unique across the union.

**Panel lines are keyed on the request, not the panel request.** A panel spanning several
categories fans into one `lab_requests` row per category, each with its own status and
timestamps. Collapsing them onto the panel request would leave no single status or
`requested_datetime` to report, so each request is its own line, all labelled with the panel.

## Output schema

D5 wide format, plus sixteen disaggregation columns, four measures and the request id.

| Column | Type | Notes |
|---|---|---|
| `metric_id` | text | Always `lab_order`. FK -> `metric_definitions.metric_id` |
| `variant_id` | text | NULL -- this is the standard definition |
| `subject_id` | varchar(255) | `lab_requests.id` on a panel line, `lab_tests.id` on a single. `not_null` |
| `period_start` | timestamp | Request placed (BL-002) |
| `period_end` | timestamp | Request published or cancelled; NULL otherwise (BL-017) |
| `period_granularity` | text | Constant `'minute'` |
| `value_numeric` | numeric | Always `1`. Additive, so a data table sums it |
| `value_boolean` | boolean | NULL -- this metric's value is the count in `value_numeric` |
| `facility_id` | varchar(255) | The resolved segment's own location's facility (BL-010). `not_null` |
| `encounter_type` | varchar(255) | The resolved segment's own `encounter_type` (BL-010). `not_null` |
| `visit_detail_concept_id` | integer | The resolved segment's OMOP Visit concept: 9201, 9202, 9203 or 0 (BL-013) |
| `visit_detail_concept_name` | text | Its OMOP name, e.g. Outpatient Visit (BL-013) |
| `sex` | varchar(255) | `clinical__person.gender_source_value` |
| `is_completed` | boolean | The request published (BL-006). Never NULL |
| `request_status` | text | The request's lifecycle status as recorded (BL-014). Never NULL: `'Not recorded'` when absent |
| `cancellation_reason` | text | Why a cancelled request was cancelled, as recorded (BL-014). Never NULL: `'Not specified'` when absent |
| `is_panel` | boolean | Whether the line is a panel or a single test (BL-002, BL-003). Never NULL |
| `department` | text | The resolved segment's own department, resolved to a name (BL-010). Never NULL |
| `location_group_name` | text | The area: the location group of the resolved segment's own location (BL-015). Never NULL: `'Not recorded'` when absent |
| `lab_order_code` | text | Panel code on a panel line, test type code on a single (BL-007). Never NULL |
| `lab_order` | text | Panel name on a panel line, test type name on a single (BL-007). Never NULL |
| `lab_test_category` | text | The request's category, as recorded (BL-008). Never NULL |
| `age_years` | integer | Age in whole years at the order, unbanded (BL-011). A measure, not a dimension |
| `turnaround__minutes` | numeric | Minutes from request to publication, for a published request; NULL otherwise (BL-016) |
| `lab_request_id` | varchar(255) | The line's request, for a distinct count of requests (BL-020). `not_null` |
| `request_to_collection__minutes` | numeric | Minutes from request to sample collection (BL-019) |
| `collection_to_published__minutes` | numeric | Minutes from sample collection to publication, for a published request (BL-019) |
| `requested__hour` | integer | Local hour the request was placed, 0–23 (BL-022). `not_null` |
| `requested__is_weekend` | boolean | The request was placed on a Saturday or Sunday (BL-022). `not_null` |

## Data tables

The Tupaia data table over this view belongs in `tupaia-data-product` at
`tamanu/data_tables/lab_order__standard.yml`, the same convention every other metric in the
family uses -- filter types, aggregation and any bands are the consumer's vocabulary, not
dbt's. This model therefore carries no `data_table_*` meta.

## Business logic

- **BL-001 (one metric, no outpatient or inpatient siblings):** the setting is a column
  (`visit_detail_concept_id`, BL-013), not a separate `metric_id`. A lab order is point-in-time: it
  resolves to exactly one segment, so it cannot belong to two settings at once, and filtering
  `visit_detail_concept_id = 9202` returns precisely the rows a separate `opd_lab_test`
  would. This matches `metric__procedure` (#1462) and `metric__imaging_request` (#1385), which
  share that shape. Diagnosis does not, and keeps its `ipd_`/`opd_` variants: a diagnosis stays
  valid to the end of the encounter, so its window can overlap an outpatient *and* an inpatient
  segment and legitimately counts in both, which no single column can express.

  **Emergency is the exception, in all three families.** `metric__ed_procedure`,
  `metric__ed_imaging_request` and `metric__ed_lab_order` are separate metrics on OMOP 9203,
  and they are what emergency cards read. Orders placed in the emergency phase carry 9203
  here.

- **BL-002 (the panel rule, and the reporting period):** a request raised from a panel is one
  order line, labelled with the panel, however many tests it holds. `is_panel` is true on
  those rows. `period_start` is `lab_requests.requested_datetime`; `period_end` is the
  request's closing time (BL-017). Both are request-level, which is coherent here because a
  line never spans more than one request (see Grain).

- **BL-003 (single-test lines):** a request raised without a panel is one order line per
  `lab_tests` row on it, labelled with the test type, `is_panel` false. A non-panel request
  with no `lab_tests` rows contributes nothing. A panel request contributes its line whether or
  not it holds any tests, since the panel branch does not read `lab_tests`, matching
  `metric__ed_lab_order`. The two branches are unioned; their id spaces are
  disjoint, so the grain assertion also guards the union.

- **BL-004 (order facts from `bases/`):** decision, Juliana, 2026-09-23. `clinical__` models
  hold what clinically happened; an order is an intent. An order that never produced anything
  is therefore absent from the clinical layer by design, and this model reads
  `bases/lab_requests`, `bases/lab_tests` and the panel bases directly. This is D10-compliant --
  D10 forbids reading `public.*`, not `bases/`. `clinical__visit_detail` and `clinical__person`
  are read only for the segment and demographics, never for the order itself. The same rule is
  *not* currently applied to imaging requests (`clinical__procedure_occurrence`) or
  prescriptions (`clinical__drug_exposure`), both of which hold intents today; see OQ-006.

- **BL-005 (membership):** every request whose status is not `deleted` or `entered-in-error`,
  including one with no status. Those two assert the order never happened. `cancelled`,
  `invalidated`, `rejected` and `sample-not-collected` are **kept** -- each was genuinely
  ordered, and they are half the requested-versus-completed story. Soft-deleted tests, requests
  and encounters and the test patient are already excluded by the `bases/` models.

- **BL-006 (completion is the request's publication):** `is_completed` is
  `lab_requests.status = 'published'`. At order-line grain a row can cover several tests, so
  the test's own `completed_date` cannot describe it -- this is a direct consequence of the
  panel rule, not an independent choice, and it is the same rule `metric__ed_lab_order` uses.

  It does **not** mean the results still stand: a request published and later invalidated,
  cancelled or rejected reads `is_completed` true. Nor does it separate a cancelled line from a
  pending one -- both are false. The request's lifecycle status was not emitted at first,
  matching `metric__ed_lab_order`; BL-014 now carries it.

- **BL-007 (order identity, as recorded):** `lab_order` and `lab_order_code` are the panel's
  name and code on a panel line and the test type's on a single. Emitted raw and ungrouped --
  classifying either is a presentation choice a deployment may set differently, so it happens
  at the data-table layer. Both are coalesced so neither is ever NULL: Tupaia exposes them as
  array filters, and an array filter silently drops a NULL row.

- **BL-008 (category):** `lab_test_category` resolves `lab_requests.lab_test_category_id`
  through `bases/reference_data`, coalesced to `'Not recorded'`. Request-level, so every line
  of a request shares it. Emitted ungrouped for the same reason as BL-007. Note
  `lookup__lab_category` is named in D2 but does not exist, so this is the deployment's own
  reference-data name.

- **BL-009 (no result, and therefore no positivity):** `clinical__measurement` is not joined.
  A panel line covers several tests and so several results, with no single value to report, so
  the column cannot exist at this grain. Positivity was a classification over the result and
  goes with it.

  This is a deliberate loss, decided with the panel rule (Juliana, 2026-09-30): the original
  card asked for a results breakdown and a positivity rate, and neither is expressible here. A
  consumer needing them needs a per-test metric alongside this one. See OQ-003.

- **BL-010 (attribution is as-at the order, not as-it-now-stands):** the OMOP Visit concept,
  `encounter_type`, `department` and `facility_id` all come from the `clinical__visit_detail`
  segment active when the order was **placed** -- the latest segment that had started by
  `requested_datetime`, clamped to the earliest segment for a request that predates them all.

  The resolution is the shared `visit_detail__active_segment` macro, the same one
  `clinical__procedure_occurrence` and `metric__ed_lab_order` use, so every metric over an
  order or event agrees on which segment it belongs to. `metric__procedure` and
  `metric__imaging_request` read the result off `clinical__procedure_occurrence`'s
  `visit_detail_id`; a lab order has no such FK, being outside the clinical layer (BL-004), so
  it calls the macro directly.

  **Why not the encounter.** Tamanu updates `encounters.encounter_type`, `location_id` and
  `department_id` **in place** as an encounter progresses, so reading them gives the encounter
  as it now stands, not as it was at the order. The difference is not noise: on Tokelau 166 of
  2502 tests (6.6%) resolve to a different setting under the two rules, and every one runs the
  same direction -- `clinic` and `triage` reading as `admission` -- so encounter-level
  attribution systematically inflates inpatient lab activity and erases the ED and outpatient
  share, on the exact dimension the dashboard splits by. `department` drifts on 164 tests the
  same way. `facility_id` happens not to move on Tokelau, since all 350 location changes are
  within one facility, but that is a deployment fact, not a guarantee.

  **Why `requested_datetime` and not `published_datetime`.** The question is where the order was
  *placed*; and a pending or cancelled order has no publication event to anchor to at all, so
  anchoring there would leave exactly the rows this metric exists to count unattributable.

  `encounter_type` is emitted alongside the concept, raw, for a consumer that wants `vaccination`
  specifically. The two are **not** interchangeable: 9202 covers three `encounter_type` values
  and 9203 another three.

  **Inner join**, so an order whose encounter resolves to no segment is excluded rather than
  carrying a NULL facility. Every encounter has at least one segment, *provided* its
  `encounter_type` is in `map__omop_visit_type` -- an unmapped type loses its segments entirely
  (`clinical__visit_detail` BL-003) and would drop the order. Guarded at source by
  `data_test__map__omop_visit_type_coverage`.

- **BL-011 (age is a measure):** age in whole years at `requested_datetime`, via the
  `age_years` macro, which owns the NULL rule. Unbanded -- an age classification is a
  presentation choice a deployment may set differently, so the consumer's data table bands it.

- **BL-012 (sensitive test types are not filtered):** `lab_test_types.is_sensitive` is
  available but is **not** applied here. Filtering it is a deployment privacy decision, not a
  definitional one, and the standard metric stays universal. A deployment that must suppress
  them does so at the data-table layer. Flagged rather than assumed -- see OQ-004.
- **BL-013 (visit concept):** `visit_detail_concept_id` and `visit_detail_concept_name` are the resolved segment's OMOP Visit concept and its name, as `clinical__visit_detail` carries them.

- **BL-014 (request status and cancellation reason):** `request_status` is
  `lab_requests.status` as recorded and `cancellation_reason` is
  `lab_requests.reason_for_cancellation`, both request-level, so every line of a request shares
  them. Emitted raw: grouping statuses into the labels a card shows (requested, cancelled,
  results pending, published) is the consumer's choice. Coalesced to `'Not recorded'` and
  `'Not specified'` so an array filter cannot drop a row. Only a cancelled request is expected
  to carry a reason. This reverses the omission in BL-006 and resolves OQ-011: `is_completed`
  keeps its meaning, and a consumer needing delivered results, or a cancelled line told apart
  from a pending one, reads `request_status` (MAUI-7028).

- **BL-015 (area):** `location_group_name` is the location group of the same segment's own
  location (BL-010), not the encounter's current one, coalesced to `'Not recorded'`. It is the
  "area" the laboratory dashboard splits by (MAUI-7028).

- **BL-016 (turnaround):** `turnaround__minutes` is the whole minutes from `requested_datetime`
  to `published_datetime`, for a request that reached `published`. This is request-level, which
  is the only turnaround coherent at order-line grain (see Purpose: the per-test turnaround
  stays absent), so every line of a request shares it. NULL while a request is pending or
  cancelled, and NULL where the publication is recorded before the request -- a recording
  error, not a negative duration. A measure, not a dimension, so it is absent from the
  registry's disaggregations.

- **BL-017 (period end is the request closing):** `period_end` is the publication time (BL-021)
  for a published request, the cancellation time (BL-018) for a request whose status is `cancelled`,
  each as recorded even where it precedes `requested_datetime`, and NULL for every other request.

- **BL-018 (cancellation time):** a cancelled request's cancellation time is the earliest
  `logged_at` of its `lab_requests_change_logs` rows whose `record_data` status is `cancelled`,
  in deployment-local time as `requested_datetime` is, and NULL when it has none. Nothing stands
  in for a missing entry: Tamanu does not sync a row's `created_at` or `updated_at`, so on
  central they time the row's arrival, while `logged_at` is written where the change happened
  and copied verbatim.

  **Caveats.** A change made on a mobile device is logged when it reaches central, so it is
  timed at central. A request cancelled before change logging began on its deployment has no
  entry, so no cancellation time and no `period_end`; the AC-007 warning counts those.

- **BL-019 (collection turnarounds):** `request_to_collection__minutes` is the whole minutes
  from `requested_datetime` to `collected_datetime` where collection is at or after the request,
  and `collection_to_published__minutes` the whole minutes from `collected_datetime` to
  `published_datetime` for a published request where publication is at or after collection.

- **BL-020 (request id):** `lab_request_id` is the line's request, carried so a consumer counts
  requests with a distinct count over it, and is not a disaggregation.

- **BL-021 (publication time):** a published request's publication time is its recorded
  `published_datetime`, else the earliest `logged_at` of its change-log rows whose status is
  `published`, and it is what BL-016, BL-017 and BL-019 read as `published_datetime`.

  **Why the fallback.** Tamanu's automatic lab result publisher publishes a request without
  recording `published_date`, so the requests it published would otherwise have no publication
  time; their change-log entry, made by the System user, is when Tamanu actually published
  them, so a backlog it works through shows as busy days.

- **BL-022 (time of placement):** `requested__hour` is the hour of `requested_datetime`, 0–23, as
  an integer, and `requested__is_weekend` is true when `requested_datetime`'s date is a Saturday
  or Sunday. Both are computed per request in `int__lab_request_status_dates`, so every line of a
  request shares them, and both are NULL there when `requested_datetime` is. Tamanu stores naive
  timestamps in the deployment's central timezone (`var('timezone')`), so both are already
  local; a deployment spanning timezones gets the central zone's hour and date. Named and
  derived as `metric__emergency_visit`'s `ed_start__hour` (its BL-016) is. Both are
  disaggregations, so a card can count requests placed out of hours.

  **No out-of-hours flag.** Which hours count as out of hours (for example outside 9am–5pm on
  weekdays) is a presentation choice a deployment may set differently, so this model emits the
  hour and the weekend flag and the consumer's data table bands them, as `metric__emergency_visit`
  BL-019 leaves its bands to the consumer.

## Acceptance criteria

| ID | Criterion | Implements | Test |
|---|---|---|---|
| AC-001 | One row per `(metric_id, subject_id)` | grain | `ac_metric__lab_order_grain` (`error`) |
| AC-002 | `metric_id` is `not_null` and always `lab_order` | BL-001 | `not_null` + `accepted_values` |
| AC-003 | Every `metric_id` exists in `metric_definitions.metric_id` | BL-001 | `relationships` (`error`) |
| AC-004 | `subject_id` is `not_null` | grain | `not_null` |
| AC-005 | `period_start` is `not_null` | BL-002 | `not_null` |
| AC-006 | `period_end`, where present, is at or after `period_start` -- **warns** on a request recorded as published or cancelled before it was placed, by design | BL-002, BL-017 | `ac_metric__lab_order_period_end_after_start` (warn) |
| AC-007 | `period_end` is populated if and only if the request is published or cancelled -- **warns** on a published request with neither a publication date nor a published change-log entry, and on a cancelled one with no cancellation time | BL-017 | `ac_metric__lab_order_period_end_only_when_closed` (warn) |
| AC-008 | `period_granularity` is `not_null` and always `'minute'` | BL-002 | `not_null` + `accepted_values` |
| AC-009 | `value_numeric` is `not_null` and always `1` | BL-001 | `not_null` + `accepted_values` |
| AC-010 | `facility_id`, `encounter_type`, `department`, `location_group_name` are `not_null` | BL-010, BL-015 | `not_null` |
| AC-011 | `is_completed`, `is_panel`, `request_status` and `cancellation_reason` are `not_null` | BL-002, BL-003, BL-006, BL-014 | `not_null` |
| AC-012 | `lab_order`, `lab_order_code`, `lab_test_category` are `not_null` | BL-007, BL-008 | `not_null` |
| AC-013 | A panel request with three tests yields ONE row labelled with the panel; a non-panel request with two tests yields one row each labelled with the test type | BL-002, BL-003 | unit test `test_metric__lab_order_grain` |
| AC-014 | A cancelled request is included with `is_completed` false and `period_end` at its cancellation; the tests of a deleted or entered-in-error request do not surface; every line carries its request's `lab_request_id` and turnarounds | BL-005, BL-006, BL-017, BL-019, BL-020 | unit test `test_metric__lab_order_grain` |
| AC-015 | A request with no status reads `request_status` `'Not recorded'` and `is_completed` false | BL-005, BL-006, BL-014 | unit test `test_metric__lab_order_edge_cases` |
| AC-016 | A panel request with no tests still yields its one line, labelled with the panel | BL-002, BL-003 | unit test `test_metric__lab_order_edge_cases` |
| AC-017 | A panel request whose panel row is missing yields one line labelled `'Not recorded'`, not dropped and not NULL | BL-002, BL-007 | unit test `test_metric__lab_order_edge_cases` |
| AC-018 | Setting, department and facility come from the segment active at the order, with the first-segment clamp | BL-010 | unit test `test_metric__lab_order_segment_attribution` |
| AC-019 | Deleted and entered-in-error requests are dropped and a request with no status kept; a request closes at its publication -- its recorded date, else the `logged_at` of its earliest change-log entry leaving it published -- or at the `logged_at` of its earliest change-log entry leaving it cancelled, and a cancelled request with no such entry stays open, with no fallback to the request's own times; a cancellation before the request still closes it at that time; each turnaround is NULL where its two times are out of order | BL-005, BL-016 to BL-019, BL-021 | unit test `test_int__lab_request_status_dates_rules` |
| AC-020 | `lab_request_id` is `not_null` | BL-020 | `ac_metric__lab_order_lab_request_id_not_null` |
| AC-021 | `request_to_collection__minutes` and `collection_to_published__minutes` are never negative | BL-019 | `ac_metric__lab_order_request_to_collection_non_negative`, `ac_metric__lab_order_collection_to_published_non_negative` |
| AC-022 | `requested__hour` is the local hour of `requested_datetime` -- 0 at midnight, 23 at 23:59 -- and `requested__is_weekend` is true on a Saturday or Sunday and false on a Friday or Monday; both are NULL when `requested_datetime` is; every line of a request carries its request's values | BL-022 | unit tests `test_int__lab_request_status_dates_requested_hour`, `test_metric__lab_order_grain` |
| AC-023 | `requested__hour` is `not_null` and between 0 and 23; `requested__is_weekend` is `not_null` | BL-022 | `ac_metric__lab_order_requested__hour_not_null`, `ac_metric__lab_order_requested__hour_range`, `ac_metric__lab_order_requested__is_weekend_not_null` |

## Registry entry

One active row in `documentations/metrics/lab.yml` -- `lab_order`, `kind: metric`,
`subject_grain: lab_order`, `status: draft`, `spec_path` pointing here, with
`disaggregations: facility_id, encounter_type, visit_detail_concept_id, visit_detail_concept_name, sex, is_completed,
request_status, cancellation_reason, is_panel, department, location_group_name, lab_order, lab_order_code, lab_test_category,
requested__hour, requested__is_weekend`.
`lab_request_id` is not a disaggregation: a consumer only takes a distinct count over it
(BL-020). The numerator counts lines on `period_start`, or on `period_end` for a consumer
counting publications or cancellations on their own dates.

Regenerate `macros/metric_definitions.sql` with
`python scripts/generate_metric_definitions_macro.py` and commit it -- CI fails on drift.

`lab_order`, `lab_order_code`, `is_panel` and `lab_test_category` are allowlisted in
`assert__metric_definitions__disaggregations` by this change. The first three are also
`metric__ed_lab_order`'s columns, which were not in the allowlist on main, so that metric warned
on them until now. `facility_id`, `encounter_type`, `sex`, `is_completed` and `department` are already admitted
by earlier metrics. `request_status` and `cancellation_reason` are allowlisted by MAUI-7145;
`location_group_name` is already admitted (encounter's).
`requested__hour` and `requested__is_weekend` were allowlisted with BL-022
(MAUI-7145), shared with `lab_test`.

## Dependencies

| Ref | Layer | Role |
|---|---|---|
| `int__lab_request_status_dates` | `intermediate/` | Each live request with its status, category, panel link, encounter, closing time and turnarounds, shared with `metric__lab_test` (BL-002, BL-003, BL-005, BL-006, BL-016 to BL-019, BL-021) |
| `lab_requests` | `bases/` | The order: timestamps, status, category, panel link and encounter, via `int__lab_request_status_dates` |
| `lab_requests_change_logs` | `bases/` | The request's change-log entries, whose earliest `cancelled` one times the cancellation and whose earliest `published` one stands in for a missing publication date, via `int__lab_request_status_dates` (BL-018, BL-021) |
| `lab_tests` | `bases/` | The single-test lines (BL-003) |
| `lab_test_types` | `bases/` | Test name and code on a single-test line (BL-007) |
| `lab_test_panel_requests` | `bases/` | Links a panel request to its panel (BL-002, BL-007) |
| `lab_test_panels` | `bases/` | Panel name and code on a panel line (BL-002, BL-007) |
| `reference_data` | `bases/` | Category name for `lab_requests.lab_test_category_id` (BL-008) |
| `departments` | `bases/` | Name of the resolved segment's `department_id` (BL-010) |
| `locations` | `bases/` | Facility id of the resolved segment's `care_site_id` (BL-010) |
| `location_groups` | `bases/` | Name of the resolved segment's location group (BL-015) |
| `clinical__visit_detail` | `clinical/` | The segment active at the order: `visit_detail_concept_id` and `visit_detail_concept_name`, `visit_detail_source_value` for `encounter_type`, plus its own `care_site_id`, `department_id` and `person_id` (BL-010) |
| `clinical__person` | `clinical/` | Sex and birth date (BL-011) |
| `visit_detail__active_segment` | macro | The as-of segment resolution and first-segment clamp (BL-010) |
| `metric_definitions` | root | Registry; `metric_id` FK target |

## Consumers

| Consumer | Use |
|---|---|
| `tupaia-data-product` `tamanu` source | Laboratory dashboard (MAUI-6837). Not yet built as of this spec |

**What a consumer must do:**

1. **Aggregate.** Sum `value_numeric`; `count(distinct subject_id)` is equally valid. A panel
   counts once. Count requests with `count(distinct lab_request_id)` (BL-020).
2. **Pick the date.** Orders placed group on `period_start`. Publications group on `period_end`
   where `is_completed`, and cancellations on `period_end` where `request_status = 'cancelled'`
   (BL-017).
3. **Know what a row is.** A panel line covers several tests, so this metric counts *ordering
   activity*, not tests performed. `is_panel` separates the two kinds of line.
4. **Not read `is_completed` as "results still stand."** A request published and later
   withdrawn still reads completed, and a cancelled line reads the same as a pending one
   (BL-006); `request_status` tells them apart (BL-014).
5. **Not expect results or positivity here.** Neither exists at this grain (BL-009).
6. **Band `age_years` and group `lab_order` / `lab_test_category` itself**, if wanted -- none
   is emitted grouped (BL-007, BL-008, BL-011).
7. **Decide on sensitive test types** (BL-012) -- this model does not filter them.

## Related

| Artefact | Relationship |
|---|---|
| `metric__lab_test` | The same requests at test grain: shares `int__lab_request_status_dates`, the segment macro and the panel rule, so a test and its order line agree on request, setting and period |
| `metric__ed_lab_order` | The ED-scoped sibling this model mirrors: same panel rule, same completion rule, same segment macro, scoped to OMOP 9203 instead of carrying the concept |
| `metric__procedure` / `metric__imaging_request` | The one-metric-across-settings shape this model follows (BL-001). They read the segment off `clinical__procedure_occurrence`'s `visit_detail_id`; a lab order calls the macro directly (BL-010) |
| `metric__encounter_diagnosis` | Keeps `ipd_`/`opd_` variants because a diagnosis's window can span two settings (BL-001), and sets the raw-and-ungrouped convention for recorded values (BL-007, BL-008) |
| `ds__lab_requests` / `ds__lab_tests` | Report-layer lab datasets at test grain, with PII -- different layer (D6), different consumer, not affected by this work |
| `metric_definitions` | The canonical registry every `metric__` view is registered against |

## Open questions

- **OQ-003 (results and positivity have no home):** the original card asked Queen of Sheba and
  Tokelau for a results breakdown, and Tokelau for a positivity rate. Neither is expressible at
  order-line grain (BL-009). `metric__lab_test` now gives the per-test grain but carries no
  result yet. Outstanding with Juliana.
- **OQ-004 (sensitive test types):** include, exclude, or include while suppressing the
  `lab_order` disaggregation. A low-volume facility plus a named panel can be revealing even in
  aggregate.
- **OQ-006 (the intent rule's existing exceptions):** BL-004's principle is not applied to
  imaging requests or prescriptions, which sit in the clinical layer today. Either grandfathered
  and documented, or unwound.
- **OQ-011 (withdrawn requests read as completed) -- resolved by BL-014:** `is_completed` is the request reaching
  `published`, so a request published and later invalidated still reads completed, and a
  cancelled line is indistinguishable from a pending one. The request's status is not emitted,
  matching `metric__ed_lab_order`, so a consumer has no way to exclude them. If a "delivered
  results" card is wanted, the status column would need to come back.

## Change log

| Date | Change |
|---|---|
| 2026-12-07 | BL-022: `requested__hour` (the local hour the request was placed, 0–23) and `requested__is_weekend` added as disaggregations, computed in `int__lab_request_status_dates` and mirroring `metric__emergency_visit`'s `ed_start__hour`, so a card can count requests placed out of hours; the out-of-hours banding stays the consumer's (MAUI-7145). New AC-022, AC-023 |
| 2026-11-29 | `period_end` is the request closing, published or cancelled, with the cancellation timed by the `logged_at` of the request's earliest cancelled change-log entry, with no fallback, a publication with no recorded date timed by its earliest published change-log entry, each shown as recorded (BL-017, BL-018, BL-021); `lab_request_id` and the two collection turnarounds added (BL-019, BL-020); request-level logic moved into `int__lab_request_status_dates`, shared with the new `metric__lab_test`. Acceptance criteria numbered. Backported to this version branch, which also gains `request_status` and `cancellation_reason` (BL-014), `location_group_name` (BL-015) and `turnaround__minutes` (BL-016), first added on later versions by MAUI-7028, so the lab metrics carry the same columns as there. The panel rule keeps this version's one-panel-per-request structure (MAUI-7145) |
| 2026-10-03 | `encounter_setting` retired: a consumer scopes a setting on `visit_detail_concept_id` and labels it with `visit_detail_concept_name` |
| 2026-09-30 | Renamed to `metric__lab_order` and moved to order-line grain: a panel is one row however many tests it holds, mirroring `metric__ed_lab_order` (Juliana). Completion becomes the request's publication, since a row can span several tests. `result`, `turnaround__minutes`, the per-test identity columns and `is_panel_request` dropped; `lab_order`, `lab_order_code` and `is_panel` added. Segment resolution uses the shared `visit_detail__active_segment` macro, and columns match `metric__ed_lab_order`: no `request_status` or `lab_request_id`, `published_datetime` carried through both branches, `subject_grain` aligned with `ed_lab_order`, and the spec brought back into line with the code (MAUI-6837) |
| 2026-09-28 | Aligned with the procedure and imaging families: `encounter_setting` in place of the raw OMOP concept, no per-setting siblings, and setting/department/facility attributed to the segment active at the order rather than the encounter as it now stands. (MAUI-6837) |
| 2026-09-23 | Added as `metric__lab_request` over `clinical__measurement`'s lab branch, then renamed to `metric__lab_test` and rewritten to source orders from `bases/`, so requested-but-unresulted and cancelled tests are counted (MAUI-6909, MAUI-6837) |
