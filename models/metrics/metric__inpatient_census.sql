-- metric__inpatient_census -- D5 metric view for the daily ward census indicators registered in
-- documentations/metrics/*.yml: inpatient_census, inpatient_available_bed,
-- inpatient_census_snapshot.
--
-- Per-subject-day grain, value_numeric 1. inpatient_census has one row per admitted patient per
-- day, in the location they occupied at the end of that day, so a sum within one day and ward is
-- the ward's census and a sum across days is patient days. inpatient_available_bed has one row
-- per bed per day, so a sum is available bed days. inpatient_census_snapshot has one row per
-- admitted patient per day per configured time of day, and is emitted only where a deployment
-- sets the times.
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

locations_change_logs as (
    select * from {{ ref('locations_change_logs') }}
),

location_groups_change_logs as (
    select * from {{ ref('location_groups_change_logs') }}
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

{% set snapshot_times = var('inpatient_census_snapshot_times', []) -%}
{% if snapshot_times -%}
-- BL-016: the times of day a deployment reads its wards at.
snapshot_times as (
    select t.snapshot_time::time as snapshot_time
    from (
        values
        {%- for snapshot_time in snapshot_times %}
        ('{{ snapshot_time }}'){{ ',' if not loop.last }}
        {%- endfor %}
    ) t (snapshot_time)
),

-- BL-016: the segment the patient was in at each time -- begun at or before it and not ended by
-- it -- within the same days the census covers. An open segment holds the patient up to the last
-- complete day.
snapshot_rows as (
    select
        s.visit_occurrence_id,
        s.person_id,
        d.census_day::date as census_day,
        s.care_site_id,
        s.department_id,
        to_char(st.snapshot_time, 'HH24:MI') as snapshot_time
    from inpatient_segments s
    cross join bounds b
    cross join snapshot_times st
    cross join lateral generate_series(
        greatest(s.visit_detail_start_datetime::date, b.first_day)::timestamp,
        least(coalesce(s.visit_detail_end_datetime::date, b.last_day), b.last_day)::timestamp,
        interval '1 day'
    ) d (census_day)
    where s.visit_detail_start_datetime <= d.census_day + st.snapshot_time
        and (
            s.visit_detail_end_datetime is null
            or d.census_day + st.snapshot_time < s.visit_detail_end_datetime
        )
),

{% endif -%}
patient_days as (
    select
        'inpatient_census' as metric_id,
        visit_occurrence_id,
        person_id,
        census_day,
        care_site_id,
        department_id,
        is_same_day,
        null::text as snapshot_time
    from day_end_rows
    union all
    select
        'inpatient_census' as metric_id,
        visit_occurrence_id,
        person_id,
        census_day,
        care_site_id,
        department_id,
        is_same_day,
        null::text as snapshot_time
    from same_day_rows
    {%- if snapshot_times %}
    union all
    select
        'inpatient_census_snapshot' as metric_id,
        visit_occurrence_id,
        person_id,
        census_day,
        care_site_id,
        department_id,
        null::boolean as is_same_day,
        snapshot_time
    from snapshot_rows
    {%- endif %}
),

-- BL-018: a snapshot row carries the same ward, department, bed, sex and age columns.
census as (
    select
        pd.metric_id,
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
        pd.is_same_day,
        pd.snapshot_time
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
    where metric_id = 'inpatient_census'
    group by facility_id
),

-- BL-013: every logged state of a location's or a location group's visibility_status.
status_changes as (
    select
        'location' as record_type,
        location_id as record_id,
        logged_at,
        logged_at_utc,
        record_data ->> 'visibility_status' as visibility_status
    from locations_change_logs
    union all
    select
        'location_group' as record_type,
        location_group_id as record_id,
        logged_at,
        logged_at_utc,
        record_data ->> 'visibility_status' as visibility_status
    from location_groups_change_logs
),

last_current as (
    select
        record_type,
        record_id,
        max(logged_at_utc) as last_current_utc
    from status_changes
    where visibility_status = 'current'
    group by record_type, record_id
),

-- BL-013: the first change since the record was last current that left it not current, so a
-- record retired, made current again and retired again is dated by the later retirement.
logged_retirements as (
    select
        sc.record_type,
        sc.record_id,
        min(sc.logged_at)::date as retired_date
    from status_changes sc
    left join last_current lc
        on lc.record_type = sc.record_type
        and lc.record_id = sc.record_id
    where sc.visibility_status <> 'current'
        and (lc.last_current_utc is null or sc.logged_at_utc > lc.last_current_utc)
    group by sc.record_type, sc.record_id
),

-- BL-012: every location that holds one patient, with the date it was retired, if it was.
-- BL-013: the earlier of the location's own retirement and its location group's. A record that
-- is current now is not retired, whatever its history.
-- BL-017: a record that is not current with no logged retirement is dated by its last update.
beds as (
    select
        loc.id as location_id,
        loc.facility_id,
        loc.location_group_id,
        coalesce(lg.name, 'Not recorded') as location_group_name,
        least(
            case
                when loc.visibility_status <> 'current'
                    then coalesce(loc_ret.retired_date, loc.updated_datetime::date)
            end,
            case
                when lg.visibility_status <> 'current'
                    then coalesce(lg_ret.retired_date, lg.updated_datetime::date)
            end
        ) as retired_date
    from locations loc
    left join location_groups lg
        on lg.id = loc.location_group_id
    left join logged_retirements loc_ret
        on loc_ret.record_type = 'location'
        and loc_ret.record_id = loc.id
    left join logged_retirements lg_ret
        on lg_ret.record_type = 'location_group'
        and lg_ret.record_id = lg.id
    where loc.max_occupancy = 1
),

-- BL-012: one row per bed per day, to the last complete day or the day before its retirement.
bed_days as (
    select
        bd.location_id,
        d.census_day::date as census_day,
        bd.facility_id,
        bd.location_group_id,
        bd.location_group_name
    from beds bd
    join facility_first_days ffd
        on ffd.facility_id = bd.facility_id
    cross join bounds b
    cross join lateral generate_series(
        ffd.first_census_day::timestamp,
        least(coalesce(bd.retired_date - 1, b.last_day), b.last_day)::timestamp,
        interval '1 day'
    ) d (census_day)
)

-- D5 wide format: value_boolean is unused by this metric.
select
    metric_id::text as metric_id,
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
    is_same_day,
    snapshot_time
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
    null::boolean as is_same_day,
    null::text as snapshot_time
from bed_days
