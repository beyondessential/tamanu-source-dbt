-- Env-aware materialisation: a table on analytics targets, a view everywhere else.
{{ config(
    materialized=('table' if target.name.startswith('analytics') else 'view'),
) }}

with -- BL-015 (see specs/reports/deceased-patients-line-list.md): a death is listed whichever partition
-- its record, encounter and facility are in, so each split base is read from every partition
all_contributing_death_causes as (
    {{ every_partition('contributing_death_causes') }}
),

all_patient_death_data as (
    {{ every_partition('patient_death_data') }}
),

all_encounters as (
    {{ every_partition('encounters') }}
),

all_departments as (
    {{ every_partition('departments') }}
),

all_locations as (
    {{ every_partition('locations') }}
),

all_location_groups as (
    {{ every_partition('location_groups') }}
),

contributing_death_causes as (
    select
        cdc.patient_death_data_id,
        array_agg(
            cdc.condition_id
            order by cdc.time_after_onset
        ) as other_conditions
    from all_contributing_death_causes cdc
    group by cdc.patient_death_data_id
),

-- BL-010: latest current death record per patient; the death workflow keeps at
-- most one current row but there is no unique constraint on patient_id so dedupe
-- defensively and prefer a finalised record when more than one current row exists
death_data as (
    select distinct on (patient_id) *
    from all_patient_death_data
    where visibility_status = 'current'
    order by patient_id asc, is_final desc nulls last, id asc
),

-- BL-013 (see specs/reports/deceased-patients-line-list.md): the encounter the patient died
-- in is the latest one whose span covers the date of death. Recording a death closes every
-- open encounter at the time of death, so several can end together, and the most recently
-- started of those is taken. metric__death makes the same match.
encounters_with_death as (
    select distinct on (e.patient_id)
        e.patient_id,
        e.start_datetime,
        e.end_datetime,
        e.location_id,
        e.department_id,
        e.clinician_id
    from all_encounters e
    join {{ ref("patients") }} p
        on p.id = e.patient_id
        and p.date_of_death between e.start_datetime and e.end_datetime
    order by e.patient_id asc, e.end_datetime desc, e.start_datetime desc, e.id asc
),

all_facilities as (
    {{ every_partition('facilities', ['id', 'name']) }}
)

select
    p.id as patient_id,
    p.display_id,
    p.first_name,
    p.last_name,
    p.date_of_birth,
    date_part('year', age(p.date_of_death::date, p.date_of_birth::date)) as age,
    p.sex,
    village.id as village_id,
    village.name as village,
    nationality.id as nationality_id,
    nationality.name as nationality,
    case
        when pdd.was_outside_health_facility then 'Died outside health facility'
        else facility.name
    end as place_of_death,
    facility.id as facility_id,
    department.id as department_id,
    department.name as department,
    location_group.id as location_group_id,
    location_group.name as location_group,
    location.id as location_id,
    location.name as location,
    p.date_of_death,
    clinician.id as attending_clinician_id,
    clinician.display_name as attending_clinician,
    primary_condition.id as primary_cause_condition_id,
    primary_condition.name as primary_cause_condition,
    case
        when pdd.primary_cause_mins_after_onset is null or pdd.primary_cause_mins_after_onset = 0
            then '0 minutes'
        when mod(pdd.primary_cause_mins_after_onset, (60 * 24 * 365)) = 0
            then concat(pdd.primary_cause_mins_after_onset / (60 * 24 * 365), ' years')
        when mod(pdd.primary_cause_mins_after_onset, (60 * 24 * 30)) = 0
            then concat(pdd.primary_cause_mins_after_onset / (60 * 24 * 30), ' months')
        when mod(pdd.primary_cause_mins_after_onset, (60 * 24 * 7)) = 0
            then concat(pdd.primary_cause_mins_after_onset / (60 * 24 * 7), ' weeks')
        when mod(pdd.primary_cause_mins_after_onset, (60 * 24)) = 0
            then concat(pdd.primary_cause_mins_after_onset / (60 * 24), ' days')
        when mod(pdd.primary_cause_mins_after_onset, 60) = 0
            then concat(pdd.primary_cause_mins_after_onset / 60, ' hours')
        else concat(pdd.primary_cause_mins_after_onset, ' minutes')
    end as time_between_onset_and_death,
    antecedent_condition_1.id as antecedent_cause_1_id,
    antecedent_condition_1.name as antecedent_cause_1,
    antecedent_condition_2.id as antecedent_cause_2_id,
    antecedent_condition_2.name as antecedent_cause_2,
    other_condition_1.id as other_condition_1_id,
    other_condition_1.name as other_condition_1,
    other_condition_2.id as other_condition_2_id,
    other_condition_2.name as other_condition_2,
    other_condition_3.id as other_condition_3_id,
    other_condition_3.name as other_condition_3,
    other_condition_4.id as other_condition_4_id,
    other_condition_4.name as other_condition_4,
    initcap(pdd.had_recent_surgery) as had_recent_surgery,
    pdd.last_surgery_date,
    surgery_reason.id as reason_for_surgery_id,
    surgery_reason.name as reason_for_surgery,
    pdd.manner as manner_of_death,
    pdd.external_cause_date,
    pdd.external_cause_location,
    initcap(pdd.was_pregnant) as was_pregnant,
    pdd.pregnancy_contributed,
    -- BL-011: null when no death form recorded (rather than defaulting to 'No')
    case
        when pdd.was_fetal_or_infant then 'Yes'
        when pdd.was_fetal_or_infant = false then 'No'
    end as was_fetal_or_infant,
    initcap(pdd.was_stillborn) as was_stillborn,
    pdd.birth_weight,
    pdd.carrier_pregnancy_weeks as completed_weeks_of_pregnancy,
    pdd.carrier_age as age_of_mother,
    pdd.mother_condition_description as condition_in_mother_affecting_fetus_or_newborn,
    -- BL-011: null when no death form recorded (rather than defaulting to 'No')
    case
        when pdd.was_within_day_of_birth then 'Yes'
        when pdd.was_within_day_of_birth = false then 'No'
    end as death_within_day_of_birth,
    pdd.hours_survived_since_birth
-- BL-009: drive from patients so every deceased patient is listed, with death
-- record detail left-joined and null where no death form exists
from {{ ref("patients") }} p
left join death_data pdd
    on pdd.patient_id = p.id
left join {{ ref("patient_additional_data") }} pd
    on pd.patient_id = p.id
left join {{ ref("reference_data") }} village
    on village.id = p.village_id
left join {{ ref("reference_data") }} nationality
    on nationality.id = pd.nationality_id
left join {{ ref("reference_data") }} primary_condition
    on primary_condition.id = pdd.primary_cause_condition_id
left join {{ ref("reference_data") }} antecedent_condition_1
    on antecedent_condition_1.id = pdd.antecedent_cause1_condition_id
left join {{ ref("reference_data") }} antecedent_condition_2
    on antecedent_condition_2.id = pdd.antecedent_cause2_condition_id
left join contributing_death_causes cdc
    on cdc.patient_death_data_id = pdd.id
left join {{ ref("reference_data") }} other_condition_1
    on other_condition_1.id = cdc.other_conditions[1]
left join {{ ref("reference_data") }} other_condition_2
    on other_condition_2.id = cdc.other_conditions[2]
left join {{ ref("reference_data") }} other_condition_3
    on other_condition_3.id = cdc.other_conditions[3]
left join {{ ref("reference_data") }} other_condition_4
    on other_condition_4.id = cdc.other_conditions[4]
left join {{ ref("reference_data") }} surgery_reason
    on surgery_reason.id = pdd.last_surgery_reason_id
left join encounters_with_death ewd
    on ewd.patient_id = p.id
left join all_departments department
    on department.id = ewd.department_id
left join all_locations location
    on location.id = ewd.location_id
-- BL-012 (see specs/reports/deceased-patients-line-list.md): the death record's facility,
-- falling back to the facility of the encounter the patient died in unless the record says
-- the death was outside a health facility. metric__death resolves the facility the same way.
left join all_facilities facility
    on facility.id = coalesce(
        pdd.facility_id,
        case when pdd.was_outside_health_facility is not true then location.facility_id end
    )
left join all_location_groups location_group
    on location_group.id = location.location_group_id
left join {{ ref("users") }} clinician
    on clinician.id = pdd.recorded_by_id
where p.date_of_death is not null
