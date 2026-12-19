{#- See specs/reports/lab-requests-summary.md for the BL clauses this model implements. -#}
with request_logs as (
    select
        lr.id as request_id,
        lr.requested_datetime::date as requested_date,
        lr.encounter_id,
        f.id as facility_id,
        f.name as facility,
        d.id as department_id,
        d.name as department,
        ltc.id as lab_test_category_id,
        ltc.name as lab_test_category,
        lrl.id as log_id,
        coalesce(lrl.status, lr.status) as status,
        coalesce(lrl.updated_datetime, lr.updated_datetime) as status_datetime,
        -- BL-011: logs set at the same time are taken in the order of the lab workflow
        case coalesce(lrl.status, lr.status)
            when 'sample-not-collected' then 1
            when 'reception_pending' then 2
            when 'results_pending' then 3
            when 'interim_results' then 4
            when 'to_be_verified' then 5
            when 'verified' then 6
            when 'published' then 7
            when 'rejected' then 8
            when 'invalidated' then 9
            else 10
        end as status_rank
    from {{ ref('lab_requests') }} lr
    left join {{ ref('lab_request_logs') }} lrl on lrl.lab_request_id = lr.id
    left join {{ ref('encounters') }} e on e.id = lr.encounter_id
    left join {{ ref('departments') }} d on d.id = coalesce(lr.department_id, e.department_id)
    left join {{ ref('facilities') }} f on f.id = d.facility_id
    left join {{ ref('reference_data') }} ltc on ltc.id = lr.lab_test_category_id
    -- BL-004
    where lr.status not in ('deleted', 'cancelled', 'entered-in-error')
        -- standard facilities only: drop a row whose facility is set but is not in `facilities`
        and (d.facility_id is null or f.id is not null)
),

ordered_logs as (
    select
        *,
        lag(status) over w as previous_status
    from request_logs
    window w as (
        partition by request_id
        order by status_datetime asc, status_rank asc, log_id asc
    )
),

-- BL-012: consecutive logs of the same status form one period, set when the first of them was set
status_periods as (
    select
        *,
        lead(status_datetime) over w as next_status_datetime
    from ordered_logs
    where previous_status is distinct from status
    window w as (
        partition by request_id
        order by status_datetime asc, status_rank asc, log_id asc
    )
),

-- BL-002 and BL-003
period_dates as (
    select
        *,
        status_datetime::date as period_start_date,
        case
            when status = 'published'
                then status_datetime::date
            when next_status_datetime is not null
                then
                    case
                        when status_datetime::date = next_status_datetime::date
                            then next_status_datetime::date
                        else (next_status_datetime - interval '1 day')::date
                    end
            else current_date
        end as status_end_date
    from status_periods
),

-- BL-013: a return to a status starts no earlier than the day after its previous period of
-- that status ends, so a request is in force once per status on any date
clipped_periods as (
    select
        *,
        greatest(
            period_start_date,
            lag(status_end_date) over (
                partition by request_id, status
                order by status_datetime asc, log_id asc
            ) + 1
        ) as status_start_date
    from period_dates
)

select
    request_id,
    requested_date,
    encounter_id,
    facility_id,
    facility,
    department_id,
    department,
    lab_test_category_id,
    lab_test_category,
    status,
    status_start_date,
    status_end_date
from clipped_periods
where status_start_date <= status_end_date
