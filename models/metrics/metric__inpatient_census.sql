-- metric__inpatient_census -- D5 metric view for the daily ward census indicators registered in
-- documentations/metrics/*.yml: inpatient_census, inpatient_available_bed.
--
-- Per-subject-day grain, value_numeric 1. inpatient_census has one row per admitted patient per
-- day, in the location they occupied at the end of that day, so a sum within one day and ward is
-- the ward's census and a sum across days is patient days. inpatient_available_bed has one row
-- per bed per day, so a sum is available bed days.
--
-- BL-014: bed occupancy is the consumer's -- inpatient_census rows where is_bed over
-- inpatient_available_bed rows, at its own grain.
--
-- See specs/dbt-model/metric__inpatient_census.md for the BL clauses this model implements.

with visit_detail as (
    select * from {{ ref('clinical__visit_detail') }}
),

person as (
    select * from {{ ref('clinical__person') }}
),

locations as (
    select * from {{ ref('locations') }}
),

location_groups as (
    select * from {{ ref('location_groups') }}
),

bounds as (
    select
        -- BL-004: the last complete day.
        ({{ get_current_date() }} - 1)::date as last_day,
        -- BL-005: the earliest day emitted.
        date '{{ var("inpatient_census_spine_start", "2000-01-01") }}' as first_day
),

inpatient_segments as (
    select
        visit_detail_id,
        visit_occurrence_id,
        person_id,
        visit_detail_start_datetime,
        visit_detail_end_datetime,
        care_site_id,
        department_id
    from visit_detail
    where visit_detail_concept_id = 9201 -- OMOP 'Inpatient Visit'
),

-- BL-002: a segment holds the patient at the end of every day from its start date to the day
-- before its end date. Consecutive segments share a boundary, so each day falls in one segment.
-- BL-004: a segment still open runs to the last complete day.
day_end_rows as (
    select
        s.visit_occurrence_id,
        s.person_id,
        d.census_day::date as census_day,
        s.care_site_id,
        s.department_id,
        false as is_same_day
    from inpatient_segments s
    cross join bounds b
    cross join lateral generate_series(
        greatest(s.visit_detail_start_datetime::date, b.first_day)::timestamp,
        least(coalesce(s.visit_detail_end_datetime::date - 1, b.last_day), b.last_day)::timestamp,
        interval '1 day'
    ) d (census_day)
),

-- BL-003: the inpatient part of each encounter, to find the stays that began and ended on one
-- date and so were in no ward at a day's end.
stays as (
    select
        visit_occurrence_id,
        min(visit_detail_start_datetime)::date as admission_date,
        max(visit_detail_end_datetime)::date as separation_date,
        bool_or(visit_detail_end_datetime is null) as is_open
    from inpatient_segments
    group by visit_occurrence_id
),

latest_segments as (
    select distinct on (visit_occurrence_id)
        visit_occurrence_id,
        person_id,
        care_site_id,
        department_id
    from inpatient_segments
    order by visit_occurrence_id asc, visit_detail_start_datetime desc, visit_detail_id desc
),

same_day_rows as (
    select
        ls.visit_occurrence_id,
        ls.person_id,
        st.admission_date as census_day,
        ls.care_site_id,
        ls.department_id,
        true as is_same_day
    from stays st
    join latest_segments ls
        on ls.visit_occurrence_id = st.visit_occurrence_id
    cross join bounds b
    where not st.is_open
        and st.admission_date = st.separation_date
        and st.admission_date between b.first_day and b.last_day
),

patient_days as (
    select
        visit_occurrence_id,
        person_id,
        census_day,
        care_site_id,
        department_id,
        is_same_day
    from day_end_rows
    union all
    select
        visit_occurrence_id,
        person_id,
        census_day,
        care_site_id,
        department_id,
        is_same_day
    from same_day_rows
),

census as (
    select
        pd.visit_occurrence_id,
        pd.census_day,
        loc.facility_id,
        pr.gender_source_value as sex,
        -- BL-010: unbanded -- banding is the consumer's.
        {{ age_years('pd.census_day', 'pr') }} as age_years,
        -- BL-008: the ward is the location's group.
        loc.id as location_id,
        loc.location_group_id,
        coalesce(lg.name, 'Not recorded') as location_group_name,
        -- BL-009: the segment's department.
        pd.department_id,
        -- BL-011: a bed is a location that holds one patient.
        coalesce(loc.max_occupancy = 1, false) as is_bed,
        pd.is_same_day
    from patient_days pd
    join person pr
        on pr.person_id = pd.person_id
    -- BL-008: the location must resolve -- inner join.
    join locations loc
        on loc.id = pd.care_site_id
    left join location_groups lg
        on lg.id = loc.location_group_id
),

-- BL-012: beds are counted from the first day their facility has a census.
facility_first_days as (
    select
        facility_id,
        min(census_day) as first_census_day
    from census
    group by facility_id
),

-- BL-012: one row per current bed per day.
-- BL-013: the bed list is the one configured now, whatever the day.
bed_days as (
    select
        loc.id as location_id,
        d.census_day::date as census_day,
        loc.facility_id,
        loc.location_group_id,
        coalesce(lg.name, 'Not recorded') as location_group_name
    from locations loc
    join facility_first_days ffd
        on ffd.facility_id = loc.facility_id
    left join location_groups lg
        on lg.id = loc.location_group_id
    cross join bounds b
    cross join
        lateral generate_series(
            ffd.first_census_day::timestamp,
            b.last_day::timestamp,
            interval '1 day'
        ) d (census_day)
    where loc.max_occupancy = 1
        and loc.visibility_status = 'current'
)

-- D5 wide format: value_boolean is unused by this metric.
select
    'inpatient_census'::text as metric_id,
    null::text as variant_id,
    visit_occurrence_id::varchar as subject_id,
    -- BL-006: each row is one day.
    census_day as period_start,
    census_day as period_end,
    'day'::text as period_granularity,
    -- BL-007: one patient, or one bed, per row.
    1::numeric as value_numeric,
    null::boolean as value_boolean,
    facility_id,
    sex,
    age_years,
    location_id,
    location_group_id,
    location_group_name,
    department_id,
    is_bed,
    is_same_day
from census

union all

select
    'inpatient_available_bed'::text as metric_id,
    null::text as variant_id,
    location_id::varchar as subject_id,
    census_day as period_start,
    census_day as period_end,
    'day'::text as period_granularity,
    1::numeric as value_numeric,
    null::boolean as value_boolean,
    facility_id,
    null::varchar as sex,
    null::int as age_years,
    location_id,
    location_group_id,
    location_group_name,
    null::varchar as department_id,
    true as is_bed,
    null::boolean as is_same_day
from bed_days
