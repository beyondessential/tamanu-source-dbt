-- metric__lab_order -- D5 metric view for the lab_order indicator registered in
-- documentations/metrics/lab.yml: lab_order (MAUI-6837).
--
-- Per-order-line (subject) grain: one row per panel request, labelled with the panel however
-- many tests it holds, and one row per lab test not attributed to a panel. From Tamanu 2.66 one
-- request can hold several panels and individual tests side by side. value_numeric 1, so a consumer aggregates at whatever grain it needs. The generic
-- counterpart to metric__ed_lab_order, carrying the segment's OMOP Visit concept rather than
-- scoping to a single setting.
--
-- BL-004: the order side is read from bases/lab_requests and bases/lab_tests directly, NOT
-- from a clinical__ model. Decision (Juliana, 2026-09-23): the OMOP clinical models record
-- what has clinically happened, and an order is an intent, not an occurrence -- a test
-- requested and never resulted has no place in the clinical layer. D10-compliant: D10 forbids
-- reading public.*, not bases/.
--
-- The registry carries the definition; this model is its implementation.
-- See specs/dbt-model/metric__lab_order.md for the BL clauses this module implements.

-- BL-005, BL-006, BL-016 to BL-019: request membership, completion, closure and turnaround,
-- shared with metric__lab_test
with live_requests as (
    select * from {{ ref('int__lab_request_status_dates') }}
),

lab_tests as (
    select * from {{ ref('lab_tests') }}
),

lab_test_types as (
    select * from {{ ref('lab_test_types') }}
),

lab_test_panel_requests as (
    select * from {{ ref('lab_test_panel_requests') }}
),

lab_test_panel_attribution as (
    select * from {{ ref('int__lab_test_panel_attribution') }}
),

lab_test_panels as (
    select * from {{ ref('lab_test_panels') }}
),

reference_data as (
    select * from {{ ref('reference_data') }}
),

visit_detail as (
    select * from {{ ref('clinical__visit_detail') }}
),

person as (
    select * from {{ ref('clinical__person') }}
),

locations as (
    select * from {{ ref('locations') }}
),

location_groups as (
    select * from {{ ref('location_groups') }}
),

departments as (
    select * from {{ ref('departments') }}
),

-- BL-002: each panel request on a request is one order line, labelled with the panel, however
-- many tests it holds. A panel request belongs to exactly one request (lab_request_id), so it
-- carries that request's status and timestamps. Does not read lab_tests: a panel with no tests
-- still yields its line.
panel_orders as (
    select
        ltpr.id::varchar as order_id,
        r.lab_request_id,
        r.visit_occurrence_id,
        r.requested_datetime,
        r.is_completed,
        r.closed_datetime,
        r.lab_test_category_id,
        r.request_status,
        r.reason_for_cancellation,
        r.turnaround__minutes,
        r.request_to_collection__minutes,
        r.collection_to_published__minutes,
        r.requested__hour,
        r.requested__is_weekend,
        true as is_panel,
        -- BL-007: emitted as recorded, coalesced so an array filter cannot drop the row
        coalesce(ltp.code, 'Not recorded') as lab_order_code,
        coalesce(ltp.name, ltp.code, 'Not recorded') as lab_order
    from live_requests r
    join lab_test_panel_requests ltpr
        on ltpr.lab_request_id = r.lab_request_id
    left join lab_test_panels ltp
        on ltp.id = ltpr.lab_test_panel_id
),

-- BL-003: every test not attributed to a panel is one order line. Attribution, including the
-- inference for pre-2.66 requests whose tests were never stamped, is int__lab_test_panel_attribution's.
test_orders as (
    select
        lt.id::varchar as order_id,
        r.lab_request_id,
        r.visit_occurrence_id,
        r.requested_datetime,
        r.is_completed,
        r.closed_datetime,
        r.lab_test_category_id,
        r.request_status,
        r.reason_for_cancellation,
        r.turnaround__minutes,
        r.request_to_collection__minutes,
        r.collection_to_published__minutes,
        r.requested__hour,
        r.requested__is_weekend,
        false as is_panel,
        -- BL-007
        coalesce(ltt.code, 'Not recorded') as lab_order_code,
        coalesce(ltt.name, ltt.code, 'Not recorded') as lab_order
    from live_requests r
    join lab_tests lt
        on lt.lab_request_id = r.lab_request_id
    join lab_test_panel_attribution a
        on a.lab_test_id = lt.id
    left join lab_test_types ltt
        on ltt.id = lt.lab_test_type_id
    where a.lab_test_panel_request_id is null
),

orders as (
    select * from panel_orders
    union all
    select * from test_orders
),

-- BL-010: the segment the patient was in when the order was placed -- the latest segment that
-- had already started by requested_datetime, clamped to the earliest when the order predates
-- every segment. Shared with clinical__procedure_occurrence and metric__ed_lab_order, so every
-- metric over an order or event agrees on which segment it belongs to; see the macro for the
-- as-of rule and the split tie-breaks.
active_segment as (
    {{ visit_detail__active_segment('orders', 'order_id', 'requested_datetime') }}
)

-- D5 wide format: value_boolean is unused by this metric. period_granularity is 'minute' --
-- an order runs from being placed to its request closing, so there is a period to close (BL-002).
select
    'lab_order'::text as metric_id,
    null::text as variant_id,
    o.order_id::varchar as subject_id,
    -- BL-002: when the order was placed
    o.requested_datetime as period_start,
    -- BL-017: when the request closed -- published or cancelled -- and NULL while it is open
    o.closed_datetime as period_end,
    'minute'::text as period_granularity,
    -- BL-001: one order line per row, so the count contribution is always 1. Additive, so a
    -- data table summing it is correct at every grain.
    1::numeric as value_numeric,
    null::boolean as value_boolean,
    loc.facility_id,
    -- BL-010: the segment's own encounter_type, finer than its OMOP Visit concept
    vd.visit_detail_source_value as encounter_type,
    -- BL-013: the segment's OMOP Visit concept and its name, as clinical__visit_detail
    -- carries them
    vd.visit_detail_concept_id,
    vd.visit_detail_concept_name,
    pr.gender_source_value as sex,
    o.is_completed,
    -- BL-014: the request's lifecycle status as recorded, so a cancelled line, a pending one and
    -- a published one can be told apart. Coalesced so an array filter cannot drop a request
    -- with no status.
    coalesce(o.request_status, 'Not recorded') as request_status,
    -- BL-014: why a cancelled request was cancelled. Coalesced for the same reason; only a
    -- cancelled request is expected to carry one, so a consumer scopes to request_status first.
    coalesce(o.reason_for_cancellation, 'Not specified') as cancellation_reason,
    -- BL-002: whether this line is a panel or a single test
    o.is_panel,
    coalesce(dept.name, 'Not recorded') as department,
    -- BL-015: the area -- the location group of the segment's own location, not the encounter's
    -- current one
    coalesce(lg.name, 'Not recorded') as location_group_name,
    -- BL-007: the panel's identity for a panel line, the test type's for a single, as
    -- recorded and ungrouped
    o.lab_order_code,
    o.lab_order,
    -- BL-008: the request's category, one per request, as recorded
    coalesce(cat.name, 'Not recorded') as lab_test_category,
    -- BL-011: age in whole years at the order, unbanded -- the classification is the
    -- consumer's
    {{ age_years('o.requested_datetime::date', 'pr') }} as age_years,
    -- BL-016: request to publication, computed per request
    o.turnaround__minutes,
    -- BL-020: the parent request, so a consumer can count distinct requests
    o.lab_request_id::varchar as lab_request_id,
    -- BL-019: request to collection and collection to publication, computed per request
    o.request_to_collection__minutes,
    o.collection_to_published__minutes,
    -- BL-022: the local hour and weekend flag of the request's placement, computed per request
    o.requested__hour,
    o.requested__is_weekend
from orders o
-- BL-010: inner join -- an order whose encounter resolves to no segment is excluded rather
-- than attributed to a NULL facility. An encounter_type missing from map__omop_visit_type
-- loses its segments entirely (clinical__visit_detail BL-003), which would drop the order;
-- guarded at source by data_test__map__omop_visit_type_coverage.
join active_segment s
    on s.order_id = o.order_id
join visit_detail vd
    on vd.visit_detail_id = s.visit_detail_id
join person pr
    on pr.person_id = vd.person_id
join locations loc
    on loc.id = vd.care_site_id
left join location_groups lg
    on lg.id = loc.location_group_id
left join departments dept
    on dept.id = vd.department_id
left join reference_data cat
    on cat.id = o.lab_test_category_id
