{% macro outpatient_appointments_line_list_report(network=none) %}
{#-
    Outpatient Appointments Line List.

    See specs/reports/outpatient-appointments-line-list.md for the BL clauses this macro
    implements.

    # BL-047: presentation only, and shared by both variants. Every row comes from
    outpatient_appointments_dataset(), which resolves the appointment, its patient, its
    area/facility and its creator; this macro builds the scope predicate and applies
    translate_label, to_char and the viewer's timezone, and nothing else. The standard and
    sensitive report models are one-line calls, so the two cannot drift.

    A deployment repo needing extra columns calls the dataset macro directly with its own
    appointment_filter and writes its own projection, rather than forking this body.

    # BL-042: every filter is pushed into the dataset's scope CTE rather than applied on the
    outside. That is what stops the creator lookup windowing the whole appointment change
    history on every run (BL-044), and it is the same move BL-030 makes in
    audit_outpatient_appointments. Unlike BL-030 there is no outer where clause acting as a
    safety net, so these predicates must be exact rather than a superset -- with the one
    deliberate exception in BL-043, which is paired with the exact bound it widens.
-#}

{%- set from_bound = parameter('fromDate', default_value='2025-01-01', data_type='date') -%}
{%- set to_bound = parameter('toDate', default_value='2025-01-31', data_type='date') -%}

{%- set appointment_filter -%}
    -- BL-043: candidate bounds on the stored character(19) start time, widened two days past
    -- each exact bound. The planner has statistics for the stored column and an index can
    -- prune it, so the scope is estimated at its real size. Two days covers the largest gap
    -- between the deployment's zone and the viewer's (UTC+14 against UTC-11). The
    -- ::character(19) cast keeps the comparison on the operators the index is built with.
    a.start_time_iso >= to_char(({{ from_bound }})::timestamp - interval '2 days', 'YYYY-MM-DD HH24:MI:SS')::character(19)
    and a.start_time_iso <= to_char(({{ to_bound }})::timestamp + interval '2 days', 'YYYY-MM-DD HH24:MI:SS')::character(19)
    -- BL-041: the range bounds the appointment's scheduled start time, not when it was
    -- booked -- the opposite of the audit report's BL-029. Tamanu binds fromDate as
    -- start-of-day and toDate as end-of-day (getReportQueryReplacements in ../tamanu), so
    -- the house `<= toDate` form covers the whole of toDate. BL-043: written through
    -- in_user_selected_date_range() so it does not cut the scope's estimate to a handful of
    -- rows, which turns the creator lookup into a loop rerun once per appointment.
    and {{ in_user_selected_date_range('a.start_datetime', from_bound, to_bound) }}
    -- BL-045: facilityId is declared by the report config's FacilityField. It went
    -- unreferenced until this macro existed, so a facility selection returned every
    -- facility's appointments.
    and case
        when {{ parameter('facilityId') }} is null then true
        else f.id = {{ parameter('facilityId') }}
    end
    and case
        when {{ parameter('locationGroupId') }} is null then true
        else lg.id = {{ parameter('locationGroupId') }}
    end
    -- BL-049 (see specs/reports/outpatient-appointments-line-list.md): multi-select. Nothing selected means every status.
    and {{ multi_select_filter('a.status::text', 'appointmentStatus') }}
    and case
        when {{ parameter('clinicianId') }} is null then true
        else a.clinician_id = {{ parameter('clinicianId') }}
    end
    and case
        when {{ parameter('appointmentTypeId') }} is null then true
        else a.appointment_type_id = {{ parameter('appointmentTypeId') }}
    end
{%- endset -%}

select
    appointment_id as "{{ translate_label('appointmentId') }}",
    display_id as "{{ translate_label('patientDisplayId') }}",
    first_name as "{{ translate_label('patientFirstName') }}",
    last_name as "{{ translate_label('patientLastName') }}",
    to_char(date_of_birth, '{{ var("date_format") }}') as "{{ translate_label('patientDateOfBirth') }}",
    age as "{{ translate_label('patientAge') }}",
    sex as "{{ translate_label('patientSex') }}",
    contact_number as "{{ translate_label('patientContactNumber') }}",
    village as "{{ translate_label('patientVillage') }}",
    billing_type as "{{ translate_label('patientBillingType') }}",
    to_char({{ to_user_selected_timezone('appointment_start_datetime') }}, '{{ var("datetime_format") }}') as "{{ translate_label('appointmentDateTime') }}",
    to_char({{ to_user_selected_timezone('appointment_end_datetime') }}, '{{ var("datetime_format") }}') as "{{ translate_label('appointmentEndDateTime') }}",
    appointment_type as "{{ translate_label('appointmentType') }}",
    appointment_status as "{{ translate_label('appointmentStatus') }}",
    clinician as "{{ translate_label('appointmentClinician') }}",
    location_group as "{{ translate_label('appointmentLocationGroup') }}",
    priority as "{{ translate_label('appointmentPriority') }}",
    -- BL-048: one column carries two kinds of value -- the recurrence description for a
    -- scheduled appointment, the literal 'No' for a one-off.
    case
        when schedule_id notnull then {{ get_recurrence_description('interval', 'frequency', 'days_of_week', 'nth_weekday') }}
        else 'No'
    end as "{{ translate_label('appointmentIsRepeating') }}",
    to_char(until_date, '{{ var("date_format") }}') as "{{ translate_label('appointmentRepeatingEndDate') }}",
    created_by as "{{ translate_label('appointmentCreatedBy') }}",
    to_char({{ to_user_selected_timezone('created_datetime') }}, '{{ var("datetime_format") }}') as "{{ translate_label('appointmentCreatedDateTime') }}"
from (
    {{ outpatient_appointments_dataset(
        network=network,
        appointment_filter=appointment_filter
    ) }}
) core
order by appointment_start_datetime

{% endmacro %}
