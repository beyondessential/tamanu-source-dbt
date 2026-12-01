-- metric__patient_letter -- D5 metric view for the patient letter indicator registered in
-- documentations/metrics/ehr_use.yml: patient_letter.
--
-- Patient letters and documents attached to a patient or an encounter, one row per document,
-- dated to the day it was created. A document on an encounter takes the facility of the
-- clinical__visit_detail segment active when it was created; a document attached to the patient
-- alone has no facility.
--
-- The registry carries the definition; this model is its implementation.
-- See specs/dbt-model/metric__patient_letter.md for BL-001..BL-005.

with document_metadata as (
    select * from {{ ref('document_metadata') }}
),

visit_detail as (
    select * from {{ ref('clinical__visit_detail') }}
),

person as (
    select * from {{ ref('clinical__person') }}
),

locations as (
    select * from {{ ref('locations') }}
),

-- BL-001, BL-002
documents as (
    select
        dm.id as event_id,
        dm.encounter_id as visit_occurrence_id,
        dm.patient_id,
        dm.created_datetime as event_datetime
    from document_metadata dm
),

encounter_documents as (
    select * from documents
    where visit_occurrence_id is not null
),

-- BL-003: the segment active when the document was created, with the first-segment clamp
active_segment as (
    {{ visit_detail__active_segment('encounter_documents', 'event_id', 'event_datetime') }}
),

event_rows as (
    -- BL-001: a document on an encounter takes the encounter's patient.
    -- BL-003: inner join -- a document whose encounter has no segment is excluded
    select
        d.event_id,
        d.event_datetime,
        loc.facility_id,
        vd.person_id
    from encounter_documents d
    join active_segment s
        on s.event_id = d.event_id
    join visit_detail vd
        on vd.visit_detail_id = s.visit_detail_id
    join locations loc
        on loc.id = vd.care_site_id

    union all

    -- BL-003: a document attached to the patient alone is kept with no facility
    select
        d.event_id,
        d.event_datetime,
        null::varchar as facility_id,
        d.patient_id as person_id
    from documents d
    where d.visit_occurrence_id is null
)

-- D5 wide format: value_boolean is unused by this metric
select
    'patient_letter'::text as metric_id,
    null::text as variant_id,
    er.event_id::varchar as subject_id,
    -- BL-002
    er.event_datetime::date as period_start,
    null::date as period_end,
    'day'::text as period_granularity,
    1::numeric as value_numeric,
    null::boolean as value_boolean,
    er.facility_id,
    -- BL-004
    pr.gender_source_value as sex,
    -- BL-004: age in whole years at period_start; the NULL rule lives in the macro
    {{ age_years('er.event_datetime::date', 'pr') }} as age_years
from event_rows er
join person pr
    on pr.person_id = er.person_id
