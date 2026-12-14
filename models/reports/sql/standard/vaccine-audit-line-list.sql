{%- set network = none -%}
{#- BL-009: the vaccinations whose change history is read, by the report's status scope and date range
    on the vaccination date. The final WHERE applies the same bounds to the same value. -#}
{%- set vaccination_filter -%}
va.status in ('RECORDED_IN_ERROR', 'HISTORICAL')
and {{ to_user_selected_timezone('va.datetime::date') }}
    >= {{ parameter('fromDate', default_value='2024-01-01', data_type='date') }}
and {{ to_user_selected_timezone('va.datetime::date') }}
    <= {{ parameter('toDate', default_value='2024-01-31', data_type='date') }}
{%- endset -%}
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
    sc.change_number as "{{ translate_label('auditChangeNumber') }}",
    -- BL-007: who made the change, when, and the status it left and entered (see specs/reports/vaccine-audit-line-list.md)
    sc.changed_by as "{{ translate_label('vaccinationModifiedBy') }}",
    to_char({{ to_user_selected_timezone('sc.changed_at') }}, '{{ var("datetime_format") }}') as "{{ translate_label('vaccinationModifiedDate') }}",
    sc.previous_status as "{{ translate_label('vaccinationPreviousStatus') }}",
    sc.new_status as "{{ translate_label('vaccinationNewStatus') }}"
from {{ partition_ref('ds__vaccinations', network) }} v
-- BL-004: one row per status change (see specs/reports/vaccine-audit-line-list.md)
join (
    {{ vaccine_status_changes_core(network=network, vaccination_filter=vaccination_filter) }}
) sc
    on sc.vaccination_id = v.vaccination_id
where
    v.vaccine_status in ('Recorded in error', 'Historical')
    and
    -- BL-008: the date range bounds the vaccination date, and every change of a vaccination in range is listed (see specs/reports/vaccine-audit-line-list.md)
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
order by v.vaccination_date, v.last_name, v.first_name, v.vaccination_id, sc.change_number
