-- int__lab_request_status_dates -- one row per live lab request, carrying its lifecycle: when it
-- was placed, collected, published or cancelled, when it closed, the minutes between, and the
-- hour and weekday of its placement.
--
-- Shared by metric__lab_order and metric__lab_test, so an order line and a test agree on which
-- requests count and on when each one closed.
--
-- See specs/dbt-model/metric__lab_order.md for the BL clauses this module implements.

with lab_requests as (
    select * from {{ ref('lab_requests') }}
),

lab_requests_change_logs as (
    select * from {{ ref('lab_requests_change_logs') }}
),

-- BL-018, BL-021: the earliest change to the request that left it 'cancelled', and the earliest
-- that left it 'published', each timed by the change log's logged_at -- when the change
-- happened, not when the row reached central. The base gives it in deployment-local time, as
-- requested_datetime is.
status_changes as (
    select
        lab_request_id,
        min(logged_at) filter (where record_data ->> 'status' = 'cancelled') as cancelled_datetime,
        min(logged_at) filter (where record_data ->> 'status' = 'published') as published_logged_datetime
    from lab_requests_change_logs
    where record_data ->> 'status' in ('cancelled', 'published')
    group by lab_request_id
),

-- BL-005: every request that was not deleted or entered in error, including one with no
-- status. Those two assert the order never happened. 'cancelled', 'invalidated', 'rejected'
-- and 'sample-not-collected' are KEPT -- each was genuinely ordered.
live_requests as (
    select
        lr.id as lab_request_id,
        lr.encounter_id as visit_occurrence_id,
        lr.requested_datetime,
        lr.collected_datetime,
        -- BL-021: a published request's publication time as recorded, else its earliest
        -- published change -- Tamanu's automatic publisher publishes without recording a date
        case
            when lr.status = 'published'
                then coalesce(lr.published_datetime, sc.published_logged_datetime)
            else lr.published_datetime
        end as published_datetime,
        -- BL-006: completion is the request's publication
        coalesce(lr.status = 'published', false) as is_completed,
        lr.status as request_status,
        lr.reason_for_cancellation,
        lr.lab_test_category_id,
        -- BL-002: the panel request the request was raised from, NULL for one raised without
        -- a panel. Tamanu before 2.66 raises a request from at most one panel.
        lr.lab_test_panel_request_id,
        -- BL-018: a cancelled request's cancellation time -- its earliest cancelled change, and
        -- NULL when the change log holds none
        case
            when lr.status = 'cancelled' then sc.cancelled_datetime
        end as cancelled_datetime
    from lab_requests lr
    left join status_changes sc
        on sc.lab_request_id = lr.id
    where lr.status is null
        or lr.status not in ('deleted', 'entered-in-error')
)

select
    lab_request_id,
    visit_occurrence_id,
    requested_datetime,
    collected_datetime,
    published_datetime,
    is_completed,
    request_status,
    reason_for_cancellation,
    lab_test_category_id,
    lab_test_panel_request_id,
    -- BL-017: the request closes at its publication, or at its cancellation, each as recorded
    case
        when is_completed then published_datetime
        when request_status = 'cancelled' then cancelled_datetime
    end as closed_datetime,
    -- BL-016: request to publication, for a published request recorded in order
    case
        when is_completed and published_datetime >= requested_datetime
            then round(extract(epoch from (published_datetime - requested_datetime)) / 60)
    end::numeric as turnaround__minutes,
    -- BL-019: request to sample collection, for a collection recorded at or after the request
    case
        when collected_datetime >= requested_datetime
            then round(extract(epoch from (collected_datetime - requested_datetime)) / 60)
    end::numeric as request_to_collection__minutes,
    -- BL-019: sample collection to publication, for a published request recorded in order
    case
        when is_completed and published_datetime >= collected_datetime
            then round(extract(epoch from (published_datetime - collected_datetime)) / 60)
    end::numeric as collection_to_published__minutes,
    -- BL-022: the hour of the day the request was placed, 0-23, and whether it was placed on a
    -- Saturday or Sunday. requested_datetime is already deployment-local (var('timezone')), so
    -- neither needs a conversion. Both are NULL when requested_datetime is.
    extract(hour from requested_datetime)::int as requested__hour,
    extract(isodow from requested_datetime) in (6, 7) as requested__is_weekend
-- BL-022: no out-of-hours flag here. Which hours count as out of hours is a presentation choice
-- a deployment may set differently, so the consumer's data table bands requested__hour.
from live_requests
