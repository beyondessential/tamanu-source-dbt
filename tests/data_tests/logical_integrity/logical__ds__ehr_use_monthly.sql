-- AC-004 (specs/dbt-model/ds__ehr_use_monthly.md): for each measure read one-to-one from a
-- metric, with no filter or date choice, the summed monthly counts equal the metric's own count.
-- One row per measure that disagrees.

{%- set one_to_one = [
    ('patients', 'metric__patient_registration'),
    ('notes', 'metric__note'),
    ('procedures', 'metric__procedure'),
    ('medications', 'metric__prescription'),
    ('deaths', 'metric__death'),
    ('diagnoses', 'metric__encounter_diagnosis'),
    ('patient_letters', 'metric__patient_letter'),
    ('registry_enrolments', 'metric__program_registry_enrolment'),
    ('registry_status_changes', 'metric__program_registry_status_change'),
    ('referrals', 'metric__referral'),
    ('users', 'metric__user_account'),
    ('patients_repeat_encounter', 'metric__patient_repeat_encounter'),
    ('patients_multi_facility', 'metric__patient_multi_facility_encounter'),
] %}

with source_counts as (
    {%- for measure, model in one_to_one %}
        select
            '{{ measure }}'::text as measure,
            sum(value_numeric) as total
        from {{ ref(model) }}
        {% if not loop.last %}union all{% endif %}
    {%- endfor %}
),

dataset_counts as (
    select
        measure,
        sum(value_numeric) as total
    from {{ ref('ds__ehr_use_monthly') }}
    group by measure
)

select
    s.measure,
    coalesce(s.total, 0) as source_total,
    coalesce(d.total, 0) as dataset_total
from source_counts s
left join dataset_counts d
    on d.measure = s.measure
where coalesce(s.total, 0) <> coalesce(d.total, 0)
