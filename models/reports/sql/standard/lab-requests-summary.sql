{#- See specs/reports/lab-requests-summary.md for the BL clauses this report implements. -#}
-- BL-009: counts come from each group's status starts and ends per date, with running
-- totals over the dates
with reporting_dates as (
    select date::date as reporting_date
    from generate_series(
            {{ parameter('fromDate', default_value='2024-01-01', data_type='text') }}::date,
            {{ parameter('toDate', default_value='2024-01-01', data_type='text') }}::date,
            '1 day'::interval
        ) date
),

bounds as (
    select
        min(reporting_date) as from_date,
        max(reporting_date) as to_date
    from reporting_dates
),

-- BL-002, BL-003 and BL-004: the status periods from int__lab_requests_history that
-- overlap the reporting dates
statuses as (
    select
        lrh.request_id,
        lrh.requested_date,
        lrh.facility,
        lrh.department,
        lrh.lab_test_category,
        lrh.status,
        lrh.status_start_date,
        lrh.status_end_date,
        b.from_date,
        b.to_date
    from {{ ref('int__lab_requests_history') }} lrh
    cross join bounds b
    where lrh.status_start_date <= lrh.status_end_date
        and lrh.status_start_date <= b.to_date
        and lrh.status_end_date >= b.from_date
        -- BL-008
        and case
            when {{ parameter('departmentId', default_value='null', data_type='text') }} is null
                then true
            else lrh.department_id = {{ parameter('departmentId', default_value='null', data_type='text') }}
        end
        and case
            when {{ parameter('facilityId', default_value='null', data_type='text') }} is null
                then true
            else lrh.facility_id = {{ parameter('facilityId', default_value='null', data_type='text') }}
        end
        and case
            when {{ parameter('labTestCategoryId', default_value='null', data_type='text') }} is null
                then true
            else lrh.lab_test_category_id = {{ parameter('labTestCategoryId', default_value='null', data_type='text') }}
        end
),

-- BL-005: requests made on a reporting date with a status in force on it
new_requests as (
    select
        facility,
        department,
        lab_test_category,
        requested_date as reporting_date,
        count(distinct request_id) as new_count
    from statuses
    where requested_date >= from_date
        and requested_date <= to_date
        and status_start_date <= requested_date
        and status_end_date >= requested_date
    group by facility, department, lab_test_category, requested_date
),

-- BL-006 and BL-007: each results pending or published status adds one on the first
-- reporting date it is in force and takes it away on the day after it ends
counted_statuses as (
    select
        facility,
        department,
        lab_test_category,
        status_start_date,
        status_end_date,
        from_date,
        to_date,
        case when status = 'results_pending' then 1 else 0 end as is_pending,
        case when status = 'published' then 1 else 0 end as is_published
    from statuses
    where status in ('results_pending', 'published')
),

daily_events as (
    select
        facility,
        department,
        lab_test_category,
        greatest(status_start_date, from_date) as reporting_date,
        0 as new_count,
        is_pending as pending_change,
        is_published as published_change
    from counted_statuses
    union all
    select
        facility,
        department,
        lab_test_category,
        status_end_date + 1 as reporting_date,
        0 as new_count,
        -is_pending as pending_change,
        -is_published as published_change
    from counted_statuses
    where status_end_date < to_date
    union all
    select
        facility,
        department,
        lab_test_category,
        reporting_date,
        new_count,
        0 as pending_change,
        0 as published_change
    from new_requests
    union all
    select
        g.facility,
        g.department,
        g.lab_test_category,
        rd.reporting_date,
        0 as new_count,
        0 as pending_change,
        0 as published_change
    from (
        select
            facility,
            department,
            lab_test_category,
            min(greatest(status_start_date, from_date)) as first_date,
            max(least(status_end_date, to_date)) as last_date
        from counted_statuses
        group by facility, department, lab_test_category
    ) g
    -- a group's counts are zero outside the dates its counted statuses span
    join reporting_dates rd
        on rd.reporting_date >= g.first_date
        and rd.reporting_date <= g.last_date
),

daily_counts as (
    select
        facility,
        department,
        lab_test_category,
        reporting_date,
        sum(new_count) as new_count,
        sum(pending_change) as pending_change,
        sum(published_change) as published_change
    from daily_events
    group by facility, department, lab_test_category, reporting_date
),

running_counts as (
    select
        facility,
        department,
        lab_test_category,
        reporting_date,
        new_count::bigint as new_count,
        (sum(pending_change) over w)::bigint as pending_count,
        (sum(published_change) over w)::bigint as published_count
    from daily_counts
    window w as (
        partition by facility, department, lab_test_category
        order by reporting_date asc
    )
)

select
    to_char(reporting_date, '{{ var("date_format") }}') as "{{ translate_label('reportingDate') }}",
    facility as "{{ translate_label('facility') }}",
    department as "{{ translate_label('department') }}",
    lab_test_category as "{{ translate_label('labTestCategory') }}",
    new_count as "{{ translate_label('labRequestNewCount') }}",
    pending_count as "{{ translate_label('labRequestPendingCount') }}",
    published_count as "{{ translate_label('labRequestPublishedCount') }}"
from running_counts
-- BL-001: a date with at least one new, results pending or published request
where new_count + pending_count + published_count > 0
-- BL-010
order by reporting_date asc, facility asc, department asc, lab_test_category asc
