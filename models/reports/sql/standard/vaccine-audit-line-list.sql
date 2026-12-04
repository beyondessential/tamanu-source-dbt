{%- set network = none -%}
select
    display_id as "{{ translate_label('patientDisplayId') }}",
    first_name as "{{ translate_label('patientFirstName') }}",
    last_name as "{{ translate_label('patientLastName') }}",
    to_char(date_of_birth, '{{ var("date_format") }}') as "{{ translate_label('patientDateOfBirth') }}",
    age as "{{ translate_label('patientAge') }}",
    sex as "{{ translate_label('patientSex') }}",
    village as "{{ translate_label('patientVillage') }}",
    to_char({{ to_user_selected_timezone('vaccination_date') }}, '{{ var("date_format") }}') as "{{ translate_label('vaccinationDate') }}",
    vaccine_name as "{{ translate_label('vaccineName') }}",
    vaccine_brand as "{{ translate_label('vaccineBrand') }}",
    disease as "{{ translate_label('vaccineDisease') }}",
    vaccine_status as "{{ translate_label('vaccinationStatus') }}",
    vaccine_schedule as "{{ translate_label('vaccineSchedule') }}",
    given_by as "{{ translate_label('vaccinationGivenBy') }}",
    recorded_by as "{{ translate_label('vaccinationRecordedBy') }}",
    modified_by as "{{ translate_label('vaccinationModifiedBy') }}",
    to_char({{ to_user_selected_timezone('updated_at') }}, '{{ var("datetime_format") }}') as "{{ translate_label('vaccinationModifiedDate') }}"
from {{ partition_ref('ds__vaccinations', network) }}
where
    vaccine_status in ('Recorded in error', 'Historical')
    and
    {{ to_user_selected_timezone('vaccination_date') }}
    >= {{ parameter('fromDate', default_value='2024-01-01', data_type='date') }}
    and
    {{ to_user_selected_timezone('vaccination_date') }}
    <= {{ parameter('toDate', default_value='2024-01-31', data_type='date') }}
    and
    case
        when {{ parameter('villageId') }} is null then true
        else village_id = {{ parameter('villageId') }}
    end
    and
    -- BL-005: multi-select. Nothing selected means every facility. (see specs/reports/report-facility-options.md)
    -- BL-006: the selection goes through multi_select_filter(), which stays valid when empty. (see specs/reports/report-facility-options.md)
    {{ multi_select_filter('facility_id::text', 'facilityId') }}
    and
    case
        when {{ parameter('category') }} is null then true
        else vaccine_category = {{ parameter('category') }}
    end
    and
    case
        when {{ parameter('vaccine') }} is null then true
        else vaccine_name = {{ parameter('vaccine') }}
    end
    and
    -- BL-001 (see specs/reports/vaccine-audit-line-list.md): multi-select. Nothing selected means every value.
    -- BL-002: the selection goes through multi_select_filter(), which stays valid when empty.
    {{ multi_select_filter('vaccine_status::text', 'status') }}
order by vaccination_date, last_name, first_name
