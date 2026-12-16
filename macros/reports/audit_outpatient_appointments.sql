{% macro audit_outpatient_appointments_report(network=none) %}

-- Outpatient Appointment Audit Report
-- One row per change event, with current and previous appointment details.
--
-- BL-029: the date range bounds when the edit was made, not the appointment's scheduled
-- time, so an administrator sees who edited appointments recently (MAUI-6183).
--
-- BL-030: the candidate filter runs before the change-log window functions, which would
-- otherwise block predicate pushdown and force a full change-log scan on every run. Every
-- predicate is re-applied in the final WHERE, so correctness never depends on the early
-- filter being exact.
--
-- BL-039: the candidate filter bounds the stored logged_at two days wider than the range, so
-- the scan reads only that window through the change log's (table_name, logged_at) index. It
-- then applies the final WHERE's own predicate to the same value -- logged_at, in local time,
-- is modified_datetime -- so the candidate set is exactly the rows the final WHERE keeps. Both
-- exact filters are case expressions, so the planner estimates them at half their input rather
-- than a fixed small fraction of it.
--
-- Business logic lives in outpatient_appointments_audit_core() alongside the dataset; this
-- macro only filters and formats.

{%- set from_bound = parameter('fromDate', default_value='2025-01-01', data_type='date') -%}
{#- BL-029: cast to date before the interval arithmetic. parameter() compiles to an untyped
    placeholder, so without the cast `:toDate + interval` reaches interval parsing and
    errors. -#}
{%- set to_bound = "(" ~ parameter('toDate', default_value='2025-01-31', data_type='date') | trim ~ ")::date" -%}

{%- set candidate_filter -%}
c.appointment_id in (
    select c2.appointment_id
    from {{ partition_ref('outpatient_appointments_change_logs', network) }} c2
    -- BL-033: resolves the facility from the event's own location_group_id, not the
    -- appointment's current row. Mirrors the core's inner joins (BL-028), so this drops only
    -- events the core would have dropped anyway.
    join {{ partition_ref('location_groups', network) }} lg2
        on lg2.id = c2.record_data ->> 'location_group_id'
    join {{ partition_ref('facilities', network) }} f2
        on f2.id = lg2.facility_id
    -- BL-039: a bound on the stored logged_at, two days wider than the range at each end, as the
    -- viewer's zone can sit up to 26 hours from the deployment's
    where c2.logged_at_tz >= (({{ from_bound }})::date - interval '2 days') at time zone '{{ var("timezone") }}'
        and c2.logged_at_tz < ({{ to_bound }} + interval '3 days') at time zone '{{ var("timezone") }}'
        -- BL-039: the final WHERE's own predicate, on the same value
        and case
            when {{ to_user_selected_timezone('c2.logged_at') }} >= {{ from_bound }}
                and {{ to_user_selected_timezone('c2.logged_at') }} < {{ to_bound }} + interval '1 day'
                then true
            else false
        end
        and case
            when {{ parameter('facilityId') }} is null then true
            else f2.id = {{ parameter('facilityId') }}
        end
)
{%- endset %}


select
    display_id as "{{ translate_label('patientDisplayId') }}",
    first_name as "{{ translate_label('patientFirstName') }}",
    last_name as "{{ translate_label('patientLastName') }}",
    to_char(date_of_birth, '{{ var("date_format") }}') as "{{ translate_label('patientDateOfBirth') }}",
    change_number as "{{ translate_label('auditChangeNumber') }}",
    to_char({{ to_user_selected_timezone('start_datetime') }}, '{{ var("datetime_format") }}') as "{{ translate_label('appointmentDateTime') }}",
    appointment_type as "{{ translate_label('appointmentType') }}",
    clinician as "{{ translate_label('appointmentClinician') }}",
    location_group as "{{ translate_label('appointmentLocationGroup') }}",
    case when is_high_priority then 'Yes' else 'No' end as "{{ translate_label('appointmentPriority') }}",
    case when schedule_id is not null then 'Yes' else 'No' end as "{{ translate_label('appointmentIsRepeating') }}",
    created_by as "{{ translate_label('auditCreatedBy') }}",
    modified_by as "{{ translate_label('auditModifiedBy') }}",
    to_char({{ to_user_selected_timezone('modified_datetime') }}, '{{ var("datetime_format") }}') as "{{ translate_label('auditModifiedDateTime') }}",
    case when status = 'Cancelled' then 'Yes' else 'No' end as "{{ translate_label('appointmentIsCancelled') }}",
    to_char({{ to_user_selected_timezone('prev_start_datetime') }}, '{{ var("datetime_format") }}') as "{{ translate_label('auditPrevAppointmentDateTime') }}",
    prev_appointment_type as "{{ translate_label('auditPrevAppointmentType') }}",
    prev_clinician as "{{ translate_label('auditPrevClinician') }}",
    prev_location_group as "{{ translate_label('auditPrevLocationGroup') }}",
    case
        when prev_is_high_priority then 'Yes'
        when prev_is_high_priority is false then 'No'
    end as "{{ translate_label('auditPrevPriority') }}"
from (
    {{ outpatient_appointments_audit_core(
        network=network,
        record_id_filter=candidate_filter
    ) }}
) core
where
    -- BL-029: filters when the edit was made, not the appointment's scheduled time.
    -- Also the BL-030 safety net -- see header. The whole of toDate is in scope, because
    -- the time of day an edit was recorded matters here. BL-039: a case expression, for the
    -- planner's estimate.
    case
        when {{ to_user_selected_timezone('modified_datetime') }} >= {{ from_bound }}
            and {{ to_user_selected_timezone('modified_datetime') }} < {{ to_bound }} + interval '1 day'
            then true
        else false
    end
    and
    case
        when {{ parameter('facilityId') }} is null then true
        else facility_id = {{ parameter('facilityId') }}
    end
order by display_id, appointment_id, change_number

{% endmacro %}
