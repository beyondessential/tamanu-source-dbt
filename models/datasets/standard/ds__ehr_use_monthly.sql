-- ds__ehr_use_monthly -- monthly counts of EHR use for the BES MEL indicators (IO 1.1, IO 1.3),
-- stacked from metric__ models into one table so each deployment exposes a single data table.
--
-- One row per measure x month x facility x sex, from the combination's first month to the
-- current month, with the month's count and the running total over all history.
--
-- See specs/dbt-model/ds__ehr_use_monthly.md for BL-001..BL-010.

-- BL-009: a table on analytics targets and a view elsewhere, set here because datasets default
-- to view. Built beside the metrics it reads, in public_tupaia on analytics, where Tupaia reads
-- them (see OQ-002 in the spec).
{{ config(
    materialized=('table' if target.name.startswith('analytics') else 'view'),
    schema=('public_tupaia' if target.name.startswith('analytics') else ''),
) }}

{#-
    BL-001, BL-002: each measure, the metric it reads, and any filter or date choice. `key` is set
    only for the lab measures, which count distinct requests rather than rows (BL-003); BL-004 is
    the coalesce on the two resulted measures.
-#}
{%- set clinical_types = "('admission', 'clinic', 'emergency', 'observation', 'triage')" -%}
{%- set measures = [
    {'measure': 'patients', 'group': 'patients', 'label': 'Patients registered', 'model': 'metric__patient_registration'},
    {'measure': 'clinical_encounters', 'group': 'clinical_encounters', 'label': 'Clinical encounters', 'model': 'metric__encounter', 'where': 'encounter_type in ' ~ clinical_types},
    {'measure': 'notes', 'group': 'clinical_event', 'label': 'Notes recorded', 'model': 'metric__note'},
    {'measure': 'procedures', 'group': 'clinical_event', 'label': 'Procedures recorded', 'model': 'metric__procedure'},
    {'measure': 'lab_requests_received', 'group': 'clinical_event', 'label': 'Lab requests received', 'model': 'metric__lab_order', 'key': 'lab_request_id'},
    {'measure': 'lab_requests_resulted', 'group': 'clinical_event', 'label': 'Lab requests resulted', 'model': 'metric__lab_order', 'key': 'lab_request_id', 'date': 'coalesce(period_end, period_start)', 'where': 'is_completed'},
    {'measure': 'imaging_requests_received', 'group': 'clinical_event', 'label': 'Imaging requests received', 'model': 'metric__imaging_request'},
    {'measure': 'imaging_requests_resulted', 'group': 'clinical_event', 'label': 'Imaging requests resulted', 'model': 'metric__imaging_request', 'date': 'coalesce(period_end, period_start)', 'where': 'is_completed'},
    {'measure': 'medications', 'group': 'clinical_event', 'label': 'Medications documented', 'model': 'metric__prescription'},
    {'measure': 'vaccinations', 'group': 'clinical_event', 'label': 'Vaccinations recorded', 'model': 'metric__immunisation_dose'},
    {'measure': 'vaccinations', 'group': 'clinical_event', 'label': 'Vaccinations recorded', 'model': 'metric__immunisation_refusal'},
    {'measure': 'births', 'group': 'clinical_event', 'label': 'Births registered', 'model': 'metric__birth', 'where': "metric_id = 'birth'"},
    {'measure': 'forms', 'group': 'clinical_event', 'label': 'Forms completed', 'model': 'metric__survey_response', 'where': "survey_type in ('programs', 'obsolete')"},
    {'measure': 'referral_forms', 'group': 'clinical_event', 'label': 'Referral forms submitted', 'model': 'metric__survey_response', 'where': "survey_type = 'referral'"},
    {'measure': 'vitals', 'group': 'clinical_event', 'label': 'Vitals recorded', 'model': 'metric__survey_response', 'where': "survey_type = 'vitals'"},
    {'measure': 'deaths', 'group': 'clinical_event', 'label': 'Deaths recorded', 'model': 'metric__death'},
    {'measure': 'diagnoses', 'group': 'clinical_event', 'label': 'Diagnoses recorded', 'model': 'metric__encounter_diagnosis'},
    {'measure': 'patient_letters', 'group': 'clinical_event', 'label': 'Patient letters created', 'model': 'metric__patient_letter'},
    {'measure': 'registry_enrolments', 'group': 'clinical_event', 'label': 'Patients added to a program registry', 'model': 'metric__program_registry_enrolment'},
    {'measure': 'registry_status_changes', 'group': 'clinical_event', 'label': 'Program registry status changes', 'model': 'metric__program_registry_status_change'},
    {'measure': 'referrals', 'group': 'referrals', 'label': 'Referrals', 'model': 'metric__referral'},
    {'measure': 'referrals_completed', 'group': 'referrals', 'label': 'Referrals completed', 'model': 'metric__referral', 'where': 'is_completed'},
    {'measure': 'users', 'group': 'users', 'label': 'User accounts', 'model': 'metric__user_account', 'facility': 'null::varchar', 'sex': 'null::varchar'},
    {'measure': 'patients_repeat_encounter', 'group': 'patients_repeat_encounter', 'label': 'Patients with more than one clinical encounter', 'model': 'metric__patient_repeat_encounter'},
    {'measure': 'patients_multi_facility', 'group': 'patients_multi_facility', 'label': 'Patients seen at more than one facility', 'model': 'metric__patient_multi_facility_encounter'},
] -%}

with events as (
    {%- for m in measures %}
        {%- set value_expr = 'null::numeric' if m.get('key') else 'value_numeric::numeric' %}
        {%- set key_expr = m.key ~ '::varchar' if m.get('key') else 'null::varchar' %}
        select
            '{{ m.measure }}'::text as measure,
            '{{ m.group }}'::text as measure_group,
            '{{ m.label }}'::text as measure_label,
            ({{ m.get('date', 'period_start') }})::date as event_date,
            {{ m.get('facility', 'facility_id') }}::varchar as facility_id,
            {{ m.get('sex', 'sex') }}::varchar as sex,
            {{ value_expr }} as value_numeric,
            {{ key_expr }} as count_key
        from {{ ref(m.model) }}
        where {{ m.get('where', 'true') }}
        {% if not loop.last %}union all{% endif %}
    {%- endfor %}
),

-- BL-003, BL-007, BL-008: counts per month, sex lower-cased (users keep a NULL sex)
monthly as (
    select
        measure,
        measure_group,
        measure_label,
        date_trunc('month', event_date)::date as period_start,
        facility_id,
        case
            when measure = 'users' then null
            else coalesce(lower(sex), 'not recorded')
        end as sex,
        coalesce(sum(value_numeric), 0) + count(distinct count_key) as value_numeric
    from events
    where event_date is not null
    group by 1, 2, 3, 4, 5, 6
),

-- BL-005, BL-008: every month from the combination's first month to the current month (or its
-- last month, if an event is dated later), so a gap month still carries the running total
combinations as (
    select
        measure,
        measure_group,
        measure_label,
        facility_id,
        sex,
        min(period_start) as first_month,
        greatest(
            max(period_start),
            date_trunc('month', {{ get_current_date() }})::date
        ) as last_month
    from monthly
    group by 1, 2, 3, 4, 5
),

spine as (
    select
        c.measure,
        c.measure_group,
        c.measure_label,
        c.facility_id,
        c.sex,
        m.month_start::date as period_start
    from combinations c
    cross join lateral generate_series(c.first_month, c.last_month, interval '1 month') m (month_start)
)

select
    s.measure,
    s.measure_group,
    s.measure_label,
    s.period_start,
    'month'::text as period_granularity,
    s.facility_id,
    s.sex,
    coalesce(mo.value_numeric, 0) as value_numeric,
    -- BL-005: NULL facility and sex form their own partition
    sum(coalesce(mo.value_numeric, 0)) over (
        partition by s.measure, s.facility_id, s.sex
        order by s.period_start
        rows between unbounded preceding and current row
    ) as cumulative_value
from spine s
left join monthly mo
    on
    mo.measure = s.measure
    and mo.period_start = s.period_start
    and mo.facility_id is not distinct from s.facility_id
    and mo.sex is not distinct from s.sex
