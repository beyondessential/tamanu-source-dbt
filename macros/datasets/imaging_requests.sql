{% macro imaging_requests_dataset(network=none) %}

with results as (
    select
        imaging_request_id,
        min(datetime) as completed_datetime
    from {{ partition_ref('imaging_results', network) }}
    group by imaging_request_id
),

-- The current revision of each imaging-request note. Ranked before the note_type filter,
-- since a revision can change a note's type.
imaging_request_notes as (
    select
        n.id,
        n.record_id,
        n.note_type,
        n.content,
        n.datetime,
        n.created_datetime,
        {{ notes__revision_rank('n') }} as revision_rank
    from {{ partition_ref('notes', network) }} n
    where n.record_type = 'ImagingRequest'
),

-- In the order the notes were recorded. created_datetime and id break a same-second tie so
-- the string is stable.
imaging_area_notes as (
    select
        record_id as imaging_request_id,
        string_agg(content, ', ' order by datetime, created_datetime, id) as imaging_area
    from imaging_request_notes
    where revision_rank = 1
        and note_type = 'areaToBeImaged'
    group by record_id
),

imaging_areas as (
    select
        ir.id as imaging_request_id,
        coalesce(
            string_agg(ia.name, ', ' order by ia.name),
            n.imaging_area
        ) as imaging_area
    from {{ partition_ref('imaging_requests', network) }} ir
    left join {{ partition_ref('imaging_request_areas', network) }} ira on ira.imaging_request_id = ir.id
    left join {{ ref('reference_data') }} ia on ia.id = ira.area_id
    left join imaging_area_notes n on n.imaging_request_id = ir.id
    group by ir.id, n.imaging_area
)

select
    p.id as patient_id,
    p.display_id,
    p.first_name,
    p.last_name,
    p.date_of_birth,
    date_part('year', age(ir.datetime::date, p.date_of_birth)) as age,
    p.sex,
    v.id as village_id,
    v.name as village,
    f.id as facility_id,
    f.name as facility,
    d.id as department_id,
    d.name as department,
    lg.id as location_group_id,
    lg.name as location_group,
    ir.display_id as request_id,
    ir.datetime as requested_datetime,
    su.id as supervising_clinician_id,
    su.display_name as supervising_clinician,
    ru.id as requesting_clinician_id,
    ru.display_name as requesting_clinician,
    case
        when ir.priority = 'routine' then 'Routine'
        when ir.priority = 'urgent' then 'Urgent'
        when ir.priority = 'asap' then 'ASAP'
        when ir.priority = 'stat' then 'STAT'
        when ir.priority = 'today' then 'Today'
        else ir.priority
    end as priority,
    ir.imaging_type as imaging_type_id,
    -- BL-007: the raw code where no label exists (see specs/dbt-model/map__imaging_type.md)
    coalesce(it.label, ir.imaging_type) as imaging_type,
    areas.imaging_area,
    ir.status as status_id,
    case
        when ir.status = 'pending' then 'Pending'
        when ir.status = 'in_progress' then 'In progress'
        when ir.status = 'completed' then 'Completed'
        when ir.status = 'cancelled' then 'Cancelled'
        when ir.status = 'deleted' then 'Deleted'
        when ir.status = 'entered_in_error' then 'Entered in error'
        else 'Unknown'
    end as status,
    case
        when ir.status = 'completed' then irs.completed_datetime
    end as completed_datetime,
    case
        when ir.reason_for_cancellation = 'clinical' then 'Clinical reason'
        when ir.reason_for_cancellation = 'duplicate' then 'Duplicate'
        when ir.reason_for_cancellation = 'entered-in-error' then 'Entered in error'
        when ir.reason_for_cancellation = 'patient-discharged' then 'Patient discharged'
        when ir.reason_for_cancellation = 'patient-refused' then 'Patient refused'
        when ir.reason_for_cancellation = 'other' then 'Other'
    end as reason_for_cancellation
from {{ partition_ref('imaging_requests', network) }} ir
join {{ partition_ref('encounters', network) }} e on e.id = ir.encounter_id
join {{ ref('patients') }} p on p.id = e.patient_id
join {{ partition_ref('locations', network) }} l on l.id = e.location_id
left join {{ partition_ref('location_groups', network) }} lg on lg.id = l.location_group_id
join {{ partition_ref('facilities', network) }} f
    on f.id = l.facility_id
left join {{ partition_ref('departments', network) }} d on d.id = e.department_id
left join {{ ref('users') }} su on su.id = e.clinician_id
left join {{ ref('users') }} ru on ru.id = ir.requested_by_id
left join imaging_areas areas on areas.imaging_request_id = ir.id
left join {{ ref('reference_data') }} v on v.id = p.village_id
left join results irs on irs.imaging_request_id = ir.id
left join {{ ref('map__imaging_type') }} it on it.imaging_type = ir.imaging_type

{% endmacro %}
