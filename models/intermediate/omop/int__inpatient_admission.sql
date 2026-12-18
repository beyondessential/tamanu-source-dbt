-- int__inpatient_admission -- one row per inpatient admission, carrying every attribute
-- metric__inpatient_admission disaggregates by.
--
-- Shared base for metric__inpatient_admission and any inpatient metric added later.
--
-- Ephemeral, so this is inlined into each consumer and materialises nothing.
--
-- Spec: specs/dbt-model/metric__inpatient_admission.md

with visit_detail as (
    select * from {{ ref('clinical__visit_detail') }}
),

visit_occurrence as (
    select * from {{ ref('clinical__visit_occurrence') }}
),

person as (
    select * from {{ ref('clinical__person') }}
),

locations as (
    select * from {{ ref('locations') }}
),

-- BL-026: the admission location's group -- the ward or area.
location_groups as (
    select * from {{ ref('location_groups') }}
),

encounters as (
    select * from {{ ref('encounters') }}
),

discharges as (
    select * from {{ ref('discharges') }}
),

reference_data as (
    select * from {{ ref('reference_data') }}
),

condition_occurrence as (
    select * from {{ ref('clinical__condition_occurrence') }}
),

-- BL-017: the admission segment's own clinician, resolved to a name.
providers as (
    select * from {{ ref('ref__provider') }}
),

-- BL-018: each user's current designations, one row per user, so the join below cannot fan an
-- admission out where its clinician holds several.
clinician_designations as (
    {{ user_designation_names() }}
),

-- BL-013: at most one principal diagnosis per encounter. Tamanu does not stop a second
-- is_primary row being recorded, so the earliest is taken (condition_occurrence_id breaks a
-- datetime tie) -- without this the join below would fan out and duplicate an admission.
principal_diagnoses as (
    select
        visit_occurrence_id,
        condition_source_value,
        row_number() over (
            partition by visit_occurrence_id
            order by condition_start_datetime, condition_occurrence_id
        ) as diagnosis_rank
    from condition_occurrence
    where is_primary
),

-- BL-003: the admission segment of each encounter -- the earliest history segment whose OMOP
-- visit concept is 9201/Inpatient Visit. For a direct admission this is also the encounter's
-- first segment; for an encounter that passed through an ED/triage/observation phase first
-- (visit-level concept 262) it is the later segment where the patient actually became an
-- inpatient -- anchoring on the first segment unconditionally, as int__emergency_visits does
-- for 9203, would miss every ED-then-admitted encounter.
admission_segments as (
    select
        visit_occurrence_id,
        person_id,
        visit_detail_start_datetime as admission_start__datetime,
        care_site_id,
        department_id,
        -- BL-017
        provider_id,
        row_number() over (
            partition by visit_occurrence_id
            order by visit_detail_start_datetime, visit_detail_id
        ) as admission_rank
    from visit_detail
    where visit_detail_concept_id = 9201 -- OMOP 'Inpatient Visit'
),

-- BL-027: the segment the patient was in when discharged -- the encounter's latest segment,
-- whatever its visit concept, so a patient moved out of the admitting ward is discharged from
-- the ward they left, not the one they were admitted to.
-- One row per encounter through `distinct on`, not a rank filtered in the join: the planner
-- cannot tell how few rows a `rank = 1` filter keeps, and joins every admission to every
-- segment in a nested loop.
discharge_segments as (
    select distinct on (visit_occurrence_id)
        visit_occurrence_id,
        care_site_id
    from visit_detail
    order by visit_occurrence_id asc, visit_detail_start_datetime desc, visit_detail_id desc
),

-- BL-030: the inpatient segment the patient was in at the end of the admission day -- the
-- latest 9201 segment that started on the calendar date the admission started. A patient
-- admitted to one ward and moved to another the same day reads the second ward here, and a
-- move on a later day does not change it. One row per encounter through `distinct on`, for
-- the same planner reason as discharge_segments.
admission_day_end_segments as (
    select distinct on (visit_occurrence_id)
        visit_occurrence_id,
        care_site_id
    from (
        select
            visit_occurrence_id,
            care_site_id,
            visit_detail_start_datetime,
            visit_detail_id,
            min(visit_detail_start_datetime) over (
                partition by visit_occurrence_id
            ) as admission_start__datetime
        from visit_detail
        where visit_detail_concept_id = 9201 -- OMOP 'Inpatient Visit'
    ) inpatient_segments
    where visit_detail_start_datetime::date = admission_start__datetime::date
    order by visit_occurrence_id asc, visit_detail_start_datetime desc, visit_detail_id desc
),

-- BL-003: one row per admission, attributed to that admission segment. An encounter with no
-- segment at concept 9201 at all -- a pure ED or outpatient encounter -- has no row here.
admissions as (
    select
        -- BL-011: the encounter id is the subject. One admission segment per encounter, so
        -- this is unique across the rows emitted here.
        adm.visit_occurrence_id,
        -- BL-016: carried only to order this patient's admissions against each other, below --
        -- never selected past the next CTE, which is what keeps this model unrestricted
        -- (BL-010): the readmission flag says an admission followed another one within 30 days,
        -- not which admission, when, or for whom.
        adm.person_id,
        adm.admission_start__datetime,
        -- Encounter end is discharge from hospital. NULL = encounter still open.
        vo.visit_end_datetime as visit_end__datetime,
        loc.facility_id,
        -- BL-007: the ward is the admission segment's department, carried as the Tamanu id
        -- only -- resolving it to a name is a consumer-layer concern, same convention as
        -- facility_id (BL-009). Nullable: an admission segment recorded with no department
        -- stays NULL rather than being excluded.
        adm.department_id as admission_ward_id,
        -- BL-026: the group of the same location facility_id is taken from, resolved to its
        -- name. 'Not recorded' where the location is in no group.
        coalesce(lg.name, 'Not recorded') as admission_location_group_name,
        -- BL-028: the same group as the raw Tamanu id, for a consumer keyed on id rather than
        -- a name that can be renamed. NULL (not coalesced) where the location is in no group.
        loc.location_group_id as admission_location_group_id,
        -- BL-030: the group of the ward the patient was in at the end of the admission day,
        -- resolved to its name. 'Not recorded' where that location is in no group.
        coalesce(day_end_lg.name, 'Not recorded') as admission_day_end_location_group_name,
        -- BL-031: the same group as the raw id. NULL (not coalesced) where the location is in
        -- no group.
        day_end_loc.location_group_id as admission_day_end_location_group_id,
        -- BL-027: the discharge segment's location group, resolved to its name. NULL while
        -- the encounter is open -- there is no discharge yet -- and 'Not recorded' for a
        -- closed one whose location is in no group.
        case
            when vo.visit_end_datetime is not null then coalesce(dis_lg.name, 'Not recorded')
        end as discharge_location_group_name,
        -- BL-029: the discharge segment's location group as the raw id. NULL while the
        -- encounter is open and for a location in no group (not coalesced).
        case
            when vo.visit_end_datetime is not null then dis_loc.location_group_id
        end as discharge_location_group_id,
        pr.gender_source_value as sex,
        -- BL-005: visit-level concept 262 ('Emergency Room and Inpatient Visit') marks an
        -- admission that had a prior ED/triage/observation phase; it exists only at visit
        -- grain.
        coalesce(vo.visit_concept_id = 262, false) as is_admitted_via_emergency,
        -- BL-012: how the patient arrived, from the encounter's referral source.
        admission_source_ref.name as admission_source_raw,
        -- BL-014: how the encounter ended.
        disposition.name as discharge_disposition_raw,
        pdx.condition_source_value as principal_diagnosis_code,
        case
            when pr.year_of_birth is not null then
                extract(year from age(
                    adm.admission_start__datetime::date,
                    make_date(pr.year_of_birth, pr.month_of_birth, pr.day_of_birth)
                ))::int
        end as age_years,
        -- BL-017
        coalesce(prov.provider_name, 'Not recorded') as clinician,
        -- BL-018: that clinician's designations -- 'Not recorded' for none, or no clinician
        coalesce(cd.designations, 'Not recorded') as clinician_designation,
        -- BL-015: total time as an inpatient -- admission to discharge from hospital. NULL
        -- while the encounter is open.
        case
            when vo.visit_end_datetime is null then null
            else extract(epoch from (
                    vo.visit_end_datetime - adm.admission_start__datetime
                ))::bigint
        end as length_of_stay__seconds
    from admission_segments adm
    join person pr
        on pr.person_id = adm.person_id
    join visit_occurrence vo
        on vo.visit_occurrence_id = adm.visit_occurrence_id
    -- BL-007: facility is the admission segment's location. Inner join, so an admission whose
    -- location does not resolve is excluded rather than attributed to a NULL facility.
    join locations loc
        on loc.id = adm.care_site_id
    -- BL-026: left join -- an admission whose location is in no group still counts.
    left join location_groups lg
        on lg.id = loc.location_group_id
    -- BL-027: left joins -- every encounter has at least one segment, but an unresolved
    -- location or a location in no group must not drop the admission.
    left join discharge_segments dis_seg
        on dis_seg.visit_occurrence_id = adm.visit_occurrence_id
    left join locations dis_loc
        on dis_loc.id = dis_seg.care_site_id
    left join location_groups dis_lg
        on dis_lg.id = dis_loc.location_group_id
    -- BL-030: left joins -- the admission segment itself always qualifies, but an unresolved
    -- location or a location in no group must not drop the admission.
    left join admission_day_end_segments day_end_seg
        on day_end_seg.visit_occurrence_id = adm.visit_occurrence_id
    left join locations day_end_loc
        on day_end_loc.id = day_end_seg.care_site_id
    left join location_groups day_end_lg
        on day_end_lg.id = day_end_loc.location_group_id
    -- BL-012: the referral source lives on the encounter, not on clinical__visit_occurrence.
    join encounters enc
        on enc.id = adm.visit_occurrence_id
    -- BL-017: left join -- an admission whose segment carries no clinician still counts.
    left join providers prov
        on prov.provider_id = adm.provider_id
    left join clinician_designations cd
        on cd.user_id = prov.provider_id
    -- BL-012: left join -- an admission with no referral source still counts.
    left join reference_data admission_source_ref
        on admission_source_ref.id = enc.referral_source_id
    -- BL-014: left join -- an admission with no discharge record still counts. bases/discharges
    -- is `distinct on (encounter_id)`, so it holds one row per encounter and cannot fan out.
    left join discharges dis
        on dis.encounter_id = adm.visit_occurrence_id
    left join reference_data disposition
        on disposition.id = dis.disposition_id
    -- BL-013: left join -- an admission with no principal diagnosis still counts. Ranked to
    -- one row per encounter above, so this cannot fan out.
    left join principal_diagnoses pdx
        on pdx.visit_occurrence_id = adm.visit_occurrence_id
        and pdx.diagnosis_rank = 1
    -- BL-010: no facility sensitivity filter, so this covers standard and sensitive
    -- facilities alike.
    where adm.admission_rank = 1
),

-- BL-016: 30-day readmission. previous_discharge__datetime is this patient's immediately
-- preceding admission's visit_end__datetime, found by ordering their admissions by start time --
-- person_id exists only to define that ordering and is dropped after this CTE.
admissions_with_readmission as (
    select
        *,
        lag(visit_end__datetime) over (
            partition by person_id order by admission_start__datetime
        ) as previous_discharge__datetime
    from admissions
)

select
    visit_occurrence_id,
    admission_start__datetime,
    visit_end__datetime,
    facility_id,
    admission_ward_id,
    admission_location_group_name,
    admission_location_group_id,
    admission_day_end_location_group_name,
    admission_day_end_location_group_id,
    discharge_location_group_name,
    discharge_location_group_id,
    sex,
    age_years,
    clinician,
    clinician_designation,
    is_admitted_via_emergency,
    -- BL-012: 'Not recorded' covers an admission with no referral source. Never NULL -- the
    -- data tables expose this as an array filter, and Tupaia's array filter drops NULL rows.
    coalesce(admission_source_raw, 'Not recorded') as admission_source,
    length_of_stay__seconds,
    -- BL-015: length of stay as minutes, to two decimal places -- 0.6-second resolution, finer
    -- than any reporting need, and a fixed scale so the value is stable to compare.
    round(length_of_stay__seconds / 60.0, 2) as length_of_stay__minutes,
    principal_diagnosis_code,
    -- BL-014: 'Not recorded' covers an admission with no discharge record. Never NULL, for the
    -- same reason as admission_source.
    coalesce(discharge_disposition_raw, 'Not recorded') as discharge_disposition,
    -- BL-016: true only where the immediately preceding admission for the same patient
    -- discharged no more than 30 days before this one started. The
    -- admission_start__datetime >= previous_discharge__datetime guard excludes an overlapping
    -- pair (a data-entry anomaly, not a readmission) as well as the ordinary case of two
    -- genuinely separate admissions. False, not NULL, where there is no previous admission, or
    -- the previous one is still open (previous_discharge__datetime NULL) -- an open admission
    -- has no discharge yet to measure the gap from.
    coalesce(
        admission_start__datetime >= previous_discharge__datetime
        and admission_start__datetime - previous_discharge__datetime <= interval '30 days',
        false
    ) as is_readmission_within_30_days,
    -- BL-025: the same rule as BL-016 over a 14-day window.
    coalesce(
        admission_start__datetime >= previous_discharge__datetime
        and admission_start__datetime - previous_discharge__datetime <= interval '14 days',
        false
    ) as is_readmission_within_14_days
from admissions_with_readmission
