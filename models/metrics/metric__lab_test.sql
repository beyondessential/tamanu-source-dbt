-- metric__lab_test -- D5 metric view for the lab_test indicator registered in
-- documentations/metrics/lab.yml: lab_test (MAUI-7145).
--
-- Per-test (subject) grain: one row per lab test on a live request, including each test inside
-- a panel, value_numeric 1. The test-level companion to metric__lab_order: the same requests,
-- the same request-level context and the same segment attribution, counted per test rather than
-- per order line.
--
-- See specs/dbt-model/metric__lab_test.md for the BL clauses this model implements.

-- BL-002: request membership, completion, closure and turnaround, shared with metric__lab_order
with live_requests as (
    select * from {{ ref('int__lab_request_status_dates') }}
),

lab_tests as (
    select * from {{ ref('lab_tests') }}
),

-- BL-009: no filter on is_sensitive -- suppressing a sensitive test is the data table's decision
lab_test_types as (
    select * from {{ ref('lab_test_types') }}
),

lab_test_panel_requests as (
    select * from {{ ref('lab_test_panel_requests') }}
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

-- BL-001: every test on a live request, whether or not it sits in a panel
tests as (
    select
        lt.id::varchar as test_id,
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
        -- BL-004: the test type, as recorded and ungrouped
        coalesce(ltt.code, 'Not recorded') as lab_test_code,
        coalesce(ltt.name, ltt.code, 'Not recorded') as lab_test,
        -- BL-005: the panel the test belongs to -- the panel its request was raised from, as
        -- metric__lab_order labels the request's panel line. Tamanu before 2.66 raises a request
        -- from at most one panel, so every test on it belongs to that panel.
        case
            when r.lab_test_panel_request_id is null then 'Not in a panel'
            else coalesce(ltp.code, 'Not recorded')
        end as lab_test_panel_code,
        case
            when r.lab_test_panel_request_id is null then 'Not in a panel'
            else coalesce(ltp.name, ltp.code, 'Not recorded')
        end as lab_test_panel
    from live_requests r
    join lab_tests lt
        on lt.lab_request_id = r.lab_request_id
    left join lab_test_panel_requests ltpr
        on ltpr.id = r.lab_test_panel_request_id
    left join lab_test_panels ltp
        on ltp.id = ltpr.lab_test_panel_id
    left join lab_test_types ltt
        on ltt.id = lt.lab_test_type_id
),

-- BL-006: the segment the patient was in when the request was placed, resolved by the same
-- macro and on the same timestamp as metric__lab_order, so a test and its order line agree
active_segment as (
    {{ visit_detail__active_segment('tests', 'test_id', 'requested_datetime') }}
)

-- D5 wide format: value_boolean is unused by this metric. period_granularity is 'minute' --
-- a test runs from its request being placed to the request closing.
select
    'lab_test'::text as metric_id,
    null::text as variant_id,
    t.test_id as subject_id,
    -- BL-003: when the request was placed
    t.requested_datetime as period_start,
    -- BL-003: when the request closed -- published or cancelled -- and NULL while it is open
    t.closed_datetime as period_end,
    'minute'::text as period_granularity,
    -- BL-001: one test per row
    1::numeric as value_numeric,
    null::boolean as value_boolean,
    loc.facility_id,
    -- BL-006: the segment's own encounter_type and OMOP Visit concept
    vd.visit_detail_source_value as encounter_type,
    vd.visit_detail_concept_id,
    vd.visit_detail_concept_name,
    pr.gender_source_value as sex,
    -- BL-002: request-level, shared by every test on the request
    t.is_completed,
    coalesce(t.request_status, 'Not recorded') as request_status,
    coalesce(t.reason_for_cancellation, 'Not specified') as cancellation_reason,
    coalesce(dept.name, 'Not recorded') as department,
    coalesce(lg.name, 'Not recorded') as location_group_name,
    t.lab_test_code,
    t.lab_test,
    t.lab_test_panel_code,
    t.lab_test_panel,
    coalesce(cat.name, 'Not recorded') as lab_test_category,
    -- BL-007: age in whole years at the request, unbanded
    {{ age_years('t.requested_datetime::date', 'pr') }} as age_years,
    -- BL-002: the request's turnaround, shared by every test on the request
    t.turnaround__minutes,
    -- BL-008: the parent request, so a consumer can count distinct requests
    t.lab_request_id::varchar as lab_request_id,
    t.request_to_collection__minutes,
    t.collection_to_published__minutes,
    -- BL-010: the local hour and weekend flag of the request's placement, shared by every test
    -- on the request
    t.requested__hour,
    t.requested__is_weekend
from tests t
-- BL-006: inner join -- a test whose encounter resolves to no segment is excluded, as its order
-- line is in metric__lab_order
join active_segment s
    on s.test_id = t.test_id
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
    on cat.id = t.lab_test_category_id
