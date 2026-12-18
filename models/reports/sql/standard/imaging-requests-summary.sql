{%- set network = none -%}
{#- See specs/reports/imaging-requests-summary.md for the BL clauses this report implements. -#}
with reporting_dates as (
    select date::date as date
    from generate_series(
            {{ parameter('fromDate', default_value='2024-01-01', data_type='date') }},
            {{ parameter('toDate', default_value='2024-01-31', data_type='date') }},
            '1 day'::interval
        ) date
),

bounds as (
    select
        min(date) as from_date,
        max(date) as to_date
    from reporting_dates
),

-- BL-004: requested and completed dates in the viewer's timezone
request_dates as (
    select
        ir.facility,
        ir.facility_id,
        ir.department,
        ir.department_id,
        ir.imaging_type,
        ir.request_id,
        {{ to_user_selected_timezone('ir.requested_datetime') }}::date as requested_date,
        {{ to_user_selected_timezone('ir.completed_datetime') }}::date as completed_date
    from {{ partition_ref('ds__imaging_requests', network) }} ir
    -- BL-003
    where ir.status_id not in ('cancelled', 'deleted', 'entered_in_error')
        and (ir.department_id is not null or ir.imaging_type is not null)
        -- BL-009
        and (
            case
                when {{ parameter('facilityId') }} is null then true
                else ir.facility_id = {{ parameter('facilityId') }}
            end
        )
        and (
            {{ parameter('department') }} is null or ir.department_id = {{ parameter('department') }}
        )
        and (
            case
                when {{ parameter('imagingType') }} is null then true
                else ir.imaging_type_id = {{ parameter('imagingType') }}
            end
        )
),

-- BL-002: the requests open on at least one date of the range
requests as (
    select
        r.facility,
        r.facility_id,
        r.department,
        r.department_id,
        r.imaging_type,
        r.request_id,
        r.requested_date,
        r.completed_date,
        b.from_date,
        b.to_date
    from request_dates r
    cross join bounds b
    where r.requested_date <= b.to_date
        and (r.completed_date is null or r.completed_date >= greatest(r.requested_date, b.from_date))
),

-- BL-012: a request is pending from its requested date until its completed date, and the
-- periods of requests in one group sharing a display ID merge so that display ID counts once
pending_periods as (
    select
        facility,
        facility_id,
        department,
        department_id,
        imaging_type,
        request_id,
        requested_date,
        completed_date,
        from_date,
        to_date,
        case
            when requested_date <= max(coalesce(completed_date, 'infinity'::date))
                    over (
                        partition by facility, facility_id, department, department_id, imaging_type, request_id
                        order by requested_date asc, completed_date asc
                        rows between unbounded preceding and 1 preceding
                    )
                then 0
            else 1
        end as starts_period
    from requests
),

numbered_periods as (
    select
        *,
        -- among rows with the same dates, the row that starts a period sorts first
        sum(starts_period) over (
            partition by facility, facility_id, department, department_id, imaging_type, request_id
            order by requested_date asc, completed_date asc, starts_period desc
            rows unbounded preceding
        ) as period_number
    from pending_periods
),

merged_periods as (
    select
        facility,
        facility_id,
        department,
        department_id,
        imaging_type,
        min(from_date) as from_date,
        min(to_date) as to_date,
        min(requested_date) as pending_from,
        case when bool_or(completed_date is null) then null else max(completed_date) end as pending_until
    from numbered_periods
    group by facility, facility_id, department, department_id, imaging_type, request_id, period_number
),

-- BL-010: per group and date, the change in pending requests (from the first date of the
-- range at the earliest), the display IDs requested and the display IDs completed, with a
-- zero row for every date the group's pending periods span so the running totals reach
-- dates with no event
daily_events as (
    select
        facility,
        facility_id,
        department,
        department_id,
        imaging_type,
        greatest(pending_from, from_date) as date,
        1 as pending_change,
        0 as requested,
        0 as completed
    from merged_periods
    union all
    select
        facility,
        facility_id,
        department,
        department_id,
        imaging_type,
        pending_until as date,
        -1 as pending_change,
        0 as requested,
        0 as completed
    from merged_periods
    where pending_until <= to_date
    union all
    select
        facility,
        facility_id,
        department,
        department_id,
        imaging_type,
        date,
        0 as pending_change,
        1 as requested,
        0 as completed
    from (
        select distinct
            facility,
            facility_id,
            department,
            department_id,
            imaging_type,
            request_id,
            requested_date as date
        from requests
        where requested_date >= from_date
    ) made
    union all
    select
        facility,
        facility_id,
        department,
        department_id,
        imaging_type,
        date,
        0 as pending_change,
        0 as requested,
        1 as completed
    from (
        select distinct
            facility,
            facility_id,
            department,
            department_id,
            imaging_type,
            request_id,
            completed_date as date
        from requests
        where completed_date <= to_date
    ) done
    union all
    select
        g.facility,
        g.facility_id,
        g.department,
        g.department_id,
        g.imaging_type,
        rd.date,
        0 as pending_change,
        0 as requested,
        0 as completed
    from (
        select
            facility,
            facility_id,
            department,
            department_id,
            imaging_type,
            min(greatest(pending_from, from_date)) as first_date,
            max(least(coalesce(pending_until, to_date), to_date)) as last_date
        from merged_periods
        group by facility, facility_id, department, department_id, imaging_type
    ) g
    -- a group's counts are zero outside the dates its pending periods span
    join reporting_dates rd
        on rd.date >= g.first_date
        and rd.date <= g.last_date
),

daily_counts as (
    select
        facility,
        facility_id,
        department,
        department_id,
        imaging_type,
        date,
        sum(pending_change) as pending_change,
        sum(requested) as requested,
        sum(completed) as completed
    from daily_events
    group by facility, facility_id, department, department_id, imaging_type, date
),

running_counts as (
    select
        facility,
        facility_id,
        department,
        department_id,
        imaging_type,
        date,
        requested,
        completed,
        sum(pending_change) over w as pending
    from daily_counts
    window w as (
        partition by facility, facility_id, department, department_id, imaging_type
        order by date asc
    )
)

select
    to_char(date, '{{ var("date_format") }}') as "{{ translate_label('reportingDate') }}",
    facility as "{{ translate_label('facility') }}",
    department as "{{ translate_label('department') }}",
    imaging_type as "{{ translate_label('imagingType') }}",
    -- BL-006
    requested as "{{ translate_label('imagingTotalRequests') }}",
    -- BL-007
    pending as "{{ translate_label('imagingPendingRequests') }}",
    -- BL-008
    completed as "{{ translate_label('imagingCompletedRequests') }}"
from running_counts
-- BL-001: a date with at least one open request, pending or completed on it
where pending + completed > 0
order by date asc, facility asc, facility_id asc, department asc, department_id asc, imaging_type asc
