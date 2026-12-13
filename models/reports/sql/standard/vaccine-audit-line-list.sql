{%- set network = none -%}
select
    v.display_id as "{{ translate_label('patientDisplayId') }}",
    v.first_name as "{{ translate_label('patientFirstName') }}",
    v.last_name as "{{ translate_label('patientLastName') }}",
    to_char(v.date_of_birth, '{{ var("date_format") }}') as "{{ translate_label('patientDateOfBirth') }}",
    v.age as "{{ translate_label('patientAge') }}",
    v.sex as "{{ translate_label('patientSex') }}",
    v.village as "{{ translate_label('patientVillage') }}",
    to_char({{ to_user_selected_timezone('v.vaccination_date') }}, '{{ var("date_format") }}') as "{{ translate_label('vaccinationDate') }}",
    v.vaccine_name as "{{ translate_label('vaccineName') }}",
    v.vaccine_brand as "{{ translate_label('vaccineBrand') }}",
    v.disease as "{{ translate_label('vaccineDisease') }}",
    v.vaccine_status as "{{ translate_label('vaccinationStatus') }}",
    v.vaccine_schedule as "{{ translate_label('vaccineSchedule') }}",
    v.given_by as "{{ translate_label('vaccinationGivenBy') }}",
    v.recorded_by as "{{ translate_label('vaccinationRecordedBy') }}",
    -- BL-004: who and when come from the change that put the record in its current status (see specs/reports/vaccine-audit-line-list.md)
    -- BL-006: a record with no such change shows 'Not recorded' (see specs/reports/vaccine-audit-line-list.md)
    coalesce(sc.changed_by, 'Not recorded') as "{{ translate_label('vaccinationModifiedBy') }}",
    coalesce(
        to_char({{ to_user_selected_timezone('sc.changed_at') }}, '{{ var("datetime_format") }}'),
        'Not recorded'
    ) as "{{ translate_label('vaccinationModifiedDate') }}",
    -- BL-007: the status the record left and the reason given (see specs/reports/vaccine-audit-line-list.md)
    sc.previous_status as "{{ translate_label('vaccinationPreviousStatus') }}",
    sc.reason as "{{ translate_label('vaccinationChangeReason') }}"
from {{ partition_ref('ds__vaccinations', network) }} v
left join {{ partition_ref('int__vaccine_status_changes', network) }} sc
    on sc.vaccination_id = v.vaccination_id
where
    v.vaccine_status in ('Recorded in error', 'Historical')
    and
    {{ to_user_selected_timezone('v.vaccination_date') }}
    >= {{ parameter('fromDate', default_value='2024-01-01', data_type='date') }}
    and
    {{ to_user_selected_timezone('v.vaccination_date') }}
    <= {{ parameter('toDate', default_value='2024-01-31', data_type='date') }}
    and
    case
        when {{ parameter('villageId') }} is null then true
        else v.village_id = {{ parameter('villageId') }}
    end
    and
    -- BL-005: multi-select. Nothing selected means every facility. (see specs/reports/report-facility-options.md)
    -- BL-006: the selection goes through multi_select_filter(), which stays valid when empty. (see specs/reports/report-facility-options.md)
    {{ multi_select_filter('v.facility_id::text', 'facilityId') }}
    and
    case
        when {{ parameter('category') }} is null then true
        else v.vaccine_category = {{ parameter('category') }}
    end
    and
    case
        when {{ parameter('vaccine') }} is null then true
        else v.vaccine_name = {{ parameter('vaccine') }}
    end
    and
    -- BL-001 (see specs/reports/vaccine-audit-line-list.md): multi-select. Nothing selected means every value.
    -- BL-002: the selection goes through multi_select_filter(), which stays valid when empty.
    {{ multi_select_filter('v.vaccine_status::text', 'status') }}
order by v.vaccination_date, v.last_name, v.first_name
