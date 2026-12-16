{% macro encounter_summary_core(date_field, network=none) %}
{#-
    Encounter summary rows: the patient, the encounter's movement history and its
    clinical aggregates, resolved and mostly unformatted.

    See specs/reports/encounter-summary.md for the BL clauses this macro implements.

    Callers differ only in projection: timestamps stay naive and aggregates stay as
    arrays or text, and each caller applies its own translate_label / to_char / timezone
    shift. Calling the core is what lets a deployment repo extend the report with its own
    joins instead of maintaining a copy of the body.

    BL-001: encounter_id and patient_id are the join keys an extending caller needs. The
    formatted report output exposes neither, and its patient display_id is patient-grain.

    BL-002: the projection applies no to_char and no to_user_selected_timezone. This
    governs the select list only -- the CTEs below do use both, so the compiled core
    carries nine :timezone placeholders.

    BL-003: no order by. A caller wraps this in a subquery, where ordering is not
    guaranteed to survive.

    BL-005: the parameter() filters here make this report-layer, hence macros/reports/.

    BL-006: eight outputs are already formatted, applied inside the CTEs -- the three
    discharge_*_datetime columns, the three *_datetimes arrays, and the dates embedded in
    the procedures and notes text. Seven are also shifted to the viewer's timezone; the
    procedures date is not, since procedures.date is a date with no time to shift. A
    caller needing another format for those must change the CTEs; there is no raw column
    to select.

    BL-008: the date range is filtered twice -- once exactly, on the timezone-converted
    column, and once on the stored character(19) column with the bounds widened two days
    either side. The second is what lets the scan prune; the first is what makes the
    result exact. See the note above the filter itself.
-#}

{#- The facility scope and the network partition come from encounters_core();
    see specs/dbt-model/encounters_core.md. The predicates below are this report's own
    and reference the `e` / `f` aliases that macro contracts on (its BL-003).

    localise_timestamps is left off: this core is presentation-neutral (BL-002), so the
    timezone shift belongs to whichever caller formats the output. -#}
{#- BL-008 pairs each date_field with the stored column behind it, so date_field is now a
    closed set rather than any column name that happens to exist. A new value would
    otherwise fall through to the start_datetime branch and prune on the wrong column --
    which returns a wrong, plausible-looking row set rather than failing. Fail here
    instead, at compile, where it is one line to read. -#}
{%- if date_field not in ['start_datetime', 'end_datetime'] -%}
    {{ exceptions.raise_compiler_error(
        "encounter_summary_core: date_field must be 'start_datetime' or 'end_datetime', got '"
        ~ date_field ~ "'. Adding one means pairing it with its stored *_iso column in the "
        ~ "candidate filter below -- see BL-008 of specs/reports/encounter-summary.md.") }}
{%- endif -%}

{%- set from_bound = parameter('fromDate', default_value='2024-01-01', data_type='date') -%}
{%- set to_bound = parameter('toDate', default_value='2024-01-31', data_type='date') -%}

{#- BL-008: the candidate bounds, compared against the stored character(19) columns.

    The exact predicates below compare the date column *after* to_user_selected_timezone(),
    which under `dbt compile` expands to two `at time zone` conversions whose target zone is
    the `:timezone` bind. No index can serve that -- not even an expression index, since the
    zone is only known at run time -- and the planner has no statistics for the expression
    either, so it estimates the scope CTE badly and every aggregate CTE downstream inherits
    the mistake as a hash join over a full table scan.

    These bounds fix the scan -- they reach encounters_start_date / encounters_end_date
    instead of reading the table. They do NOT fix the estimate: the exact predicates are
    still here and still unestimable, so the scope CTE is costed at a fraction of its true
    size -- measured on a populated fixture, 3 rows against 183, and 6 against 783.
    Everything downstream still plans against that wrong number, which is why BL-009 makes
    the notes join index-reachable outright rather than wait for a better estimate.

    Widened by two days at each end. The exact predicate compares the converted value, which
    can sit up to 26 hours away from the stored one (a deployment on Pacific/Kiritimati at
    UTC+14 read by a user on UTC-11). One day, the widening audit-outpatient-appointments
    BL-039 uses for its timestamptz bound, does not cover that, and the direction it fails in
    silently drops rows. The exact predicates still run unchanged, so a candidate set that is
    too wide costs a little work and changes no output; one that is too narrow loses rows.

    The format string is deliberately NOT var("datetime_format"): this is the physical shape
    of a Tamanu source column, not a presentation choice, and a deployment that localises its
    datetime format must not move it. The ::character(19) cast keeps the comparison on bpchar
    operators, which is what the btree indexes are built with -- comparing against `text`
    instead would coerce the column and put the index back out of reach. -#}
{%- set candidate_from -%}
to_char(({{ from_bound }})::timestamp - interval '2 days', 'YYYY-MM-DD HH24:MI:SS')::character(19)
{%- endset -%}
{%- set candidate_to -%}
to_char(({{ to_bound }})::timestamp + interval '2 days', 'YYYY-MM-DD HH24:MI:SS')::character(19)
{%- endset -%}

{%- set scope_filter -%}
    {# BL-032 (specs/reports/encounter-summary.md): the exact range goes through
       in_user_selected_date_range(), so the planner estimates the scope from the candidate
       bounds on the stored columns below rather than a few rows. #}
    {{ in_user_selected_date_range('e.' ~ date_field, from_bound, to_bound) }}
    {%- if date_field == 'end_datetime' %}
    and e.end_datetime is not null
    {# BL-008. end_datetime is end_date, except where an encounter records an end before its
       own start, where the base model substitutes start_date. So it is always one of those
       two columns, and never below end_date: `end_datetime <= to` implies `end_date <= to`
       outright, while the rest of the window has to admit either column or it would drop
       exactly those end-before-start rows.

       Both disjuncts are bounded at both ends. Leaving the start_date one open above still
       gives the right answer -- the exact predicates trim it -- but it turns that side into
       an open-ended index scan over everything since the lower bound, which on a populated
       replica costs an order of magnitude more buffers than the bounded form. #}
    and e.end_date_iso <= {{ candidate_to }}
    and (
        e.end_date_iso >= {{ candidate_from }}
        or (
            e.start_date_iso >= {{ candidate_from }}
            and e.start_date_iso <= {{ candidate_to }}
        )
    )
    {%- else %}
    and e.start_date_iso >= {{ candidate_from }}
    and e.start_date_iso <= {{ candidate_to }}
    {%- endif %}
    and {{ encounter_scope_common_filters() }}
    {# BL-028: the department, area and encounter type filters, applied to the scope rather
       than to the finished rows. Each restates, against encounter_history itself, the rule
       the aggregation below uses to build the value the filter used to test:

       - department: a resolved history row (BL-014) that is the creation row or a department
         change, the rows encounter_changes collects into department_ids;
       - area: the same for location, the rows that can open a new area in
         location_group_ids (BL-017 only ever removes a repeat of an area already listed);
       - encounter type: BL-025, read off encounter_history itself rather than the
         consolidation below, whose department and location joins can drop the first row
         and change the answer. Outpatient and emergency come from the visit concept of the
         first row, ordered as clinical__visit_detail orders its segments, and inpatient
         from any admission row.

       They are semi-joins on real columns, which the planner can estimate. The outer
       `where` they replace tested aggregate outputs, estimated at one row whatever the
       data, on top of a scope already costed at a fraction of its size (BL-008). At one
       row the planner drives the final joins as nested loops and re-runs each aggregate
       CTE per encounter, which is quadratic in the scope.

       The first-row test is two `exists` rather than a `limit 1` subquery compared to a
       constant: the planner gives that comparison a fixed selectivity too, and it collapses
       the estimate again as soon as a second filter is selected. #}
    and (
        {{ parameter('departmentId') }} is null
        or exists (
            select 1
            from {{ partition_ref('encounter_history', network) }} ehf
            join {{ partition_ref('departments', network) }} df
                on df.id = ehf.department_id
            join {{ partition_ref('locations', network) }} lf
                on lf.id = ehf.location_id
            where ehf.encounter_id = e.id
                and ehf.department_id = {{ parameter('departmentId') }}
                and (ehf.change_type is null or 'department' = any(ehf.change_type))
        )
    )
    and (
        {{ parameter('locationGroupId') }} is null
        or exists (
            select 1
            from {{ partition_ref('encounter_history', network) }} ehf
            join {{ partition_ref('departments', network) }} df
                on df.id = ehf.department_id
            join {{ partition_ref('locations', network) }} lf
                on lf.id = ehf.location_id
            where ehf.encounter_id = e.id
                and lf.location_group_id = {{ parameter('locationGroupId') }}
                and (ehf.change_type is null or 'location' = any(ehf.change_type))
        )
    )
    and (
        {{ parameter('encounterTypeGroup') }} is null
        {%- for group, concept_id in [('outpatient', 9202), ('emergency', 9203)] %}
        or (
            {{ parameter('encounterTypeGroup') }} = '{{ group }}'
            and exists (
                select 1
                from {{ partition_ref('encounter_history', network) }} ehf
                join {{ ref('map__omop_visit_type') }} vmf
                    on vmf.local_code = ehf.encounter_type
                where ehf.encounter_id = e.id
                    and vmf.concept_id = {{ concept_id }}
                    and not exists (
                        select 1
                        from {{ partition_ref('encounter_history', network) }} ehp
                        where ehp.encounter_id = ehf.encounter_id
                            and (ehp.datetime, ehp.id::varchar) < (ehf.datetime, ehf.id::varchar)
                    )
            )
        )
        {%- endfor %}
        or (
            {{ parameter('encounterTypeGroup') }} = 'inpatient'
            and exists (
                select 1
                from {{ partition_ref('encounter_history', network) }} ehf
                join {{ ref('map__omop_visit_type') }} vmf
                    on vmf.local_code = ehf.encounter_type
                where ehf.encounter_id = e.id
                    and vmf.concept_id = 9201
            )
        )
    )
{%- endset -%}

with encounters_in_scope as (
    select
        encounter_id,
        start_datetime,
        end_datetime,
        patient_id,
        location_id,
        department_id,
        clinician_id,
        patient_billing_type_id,
        reason_for_encounter,
        facility
    from (
        {{ encounters_core(network=network, extra_predicates=scope_filter) }}
    ) scope
),


{#- BL-027: the scope's encounter_history rows, read once for the output. The filters in
    the scope CTE (BL-028) read encounter_history themselves, and only when selected. -#}
history_in_scope as (
    select
        eh.id,
        eh.encounter_id,
        eh.datetime,
        eh.change_type,
        eh.updated_by_id,
        eh.department_id,
        eh.location_id,
        eh.encounter_type
    from {{ partition_ref('encounter_history', network) }} eh
    join encounters_in_scope eis
        on eis.encounter_id = eh.encounter_id
),

{#- Not shared with admissions_dataset's identically named CTE: they differ in drive
    direction, history scope, join strictness, which actor they resolve and both
    row_number() derivations. Enumerated in specs/dbt-model/ds__admissions.md. -#}
encounter_history_consolidated as (
    select
        eh.encounter_id,
        eh.datetime,
        eh.change_type,
        eh.updated_by_id,
        eh.department_id,
        eh.location_id,
        eh.encounter_type,
        actor.display_name as updated_by_name,
        d.name as department_name,
        l.name as location_name,
        lg.id as location_group_id,
        lg.name as location_group_name,
        row_number() over (
            partition by eh.encounter_id, eh.change_type
            order by eh.datetime
        ) as change_sequence,
        lag(lg.id) over (
            partition by eh.encounter_id
            order by eh.datetime
        ) as prev_location_group_id
    from history_in_scope eh
    -- BL-007 (specs/reports/encounter-summary.md): eh.updated_by_id is nullable at
    -- source, unlike department_id / location_id / examiner_id, so the actor join is a
    -- left join -- a history row with no actor is kept, with a null clinician name.
    left join {{ ref('users') }} actor
        on actor.id = eh.updated_by_id
    -- BL-014: a history row whose department or location does not resolve is dropped
    join {{ partition_ref('departments', network) }} d
        on d.id = eh.department_id
    join {{ partition_ref('locations', network) }} l
        on l.id = eh.location_id
    left join {{ partition_ref('location_groups', network) }} lg
        on lg.id = l.location_group_id
),

encounter_changes as (
    select
        encounter_id,
        
        -- Location changes: tracks all location changes throughout the encounter
        array_agg(
            to_char({{ to_user_selected_timezone('datetime') }}, '{{ var("datetime_format") }}')
            order by datetime
        ) filter (where change_type is null or 'location' = any(change_type)) as location_datetimes,
        string_agg(
            location_name, ', '
            order by datetime
        ) filter (where change_type is null or 'location' = any(change_type)) as locations,

        -- Location group changes: tracks location group changes (only when group actually changes)
        -- BL-017: a location change within the same group is not a new area
        array_agg(
            to_char({{ to_user_selected_timezone('datetime') }}, '{{ var("datetime_format") }}')
            order by datetime
        ) filter (where change_type is null or ('location' = any(change_type) and location_group_id is distinct from prev_location_group_id)) as location_group_datetimes,
        array_agg(
            location_group_id
            order by datetime
        ) filter (where change_type is null or ('location' = any(change_type) and location_group_id is distinct from prev_location_group_id)) as location_group_ids,
        string_agg(
            location_group_name, ', '
            order by datetime
        ) filter (where change_type is null or ('location' = any(change_type) and location_group_id is distinct from prev_location_group_id)) as location_groups,

        -- Department changes: tracks all department changes throughout the encounter
        array_agg(
            to_char({{ to_user_selected_timezone('datetime') }}, '{{ var("datetime_format") }}')
            order by datetime
        ) filter (where change_type is null or 'department' = any(change_type)) as department_datetimes,
        array_agg(
            department_id
            order by datetime
        ) filter (where change_type is null or 'department' = any(change_type)) as department_ids,
        string_agg(
            department_name, ', '
            order by datetime
        ) filter (where change_type is null or 'department' = any(change_type)) as departments,

        -- Encounter type changes: tracks encounter type progression (emergency types)
        string_agg(
            case
                when encounter_type = 'triage' then 'Triage'
                when encounter_type = 'observation' then 'Active ED care'
                when encounter_type = 'emergency' then 'Emergency short stay'
            end, ', '
            order by datetime
        ) filter (where change_type is null or 'encounter_type' = any(change_type)) as encounter_type_emergency,

        -- Encounter type changes: tracks encounter type progression (inpatient types)
        string_agg(
            case
                when encounter_type = 'admission' then 'Hospital admission'
            end, ', '
            order by datetime
        ) filter (where change_type is null or 'encounter_type' = any(change_type)) as encounter_type_inpatient,

        -- Encounter type changes: tracks encounter type progression (outpatient types)
        string_agg(
            case
                when encounter_type = 'clinic' then 'Clinic'
                when encounter_type = 'imaging' then 'Imaging'
                when encounter_type = 'surveyResponse' then 'Survey response'
                when encounter_type = 'vaccination' then 'Vaccination'
            end, ', '
            order by datetime
        ) filter (where change_type is null or 'encounter_type' = any(change_type)) as encounter_type_outpatient,

        -- BL-018: encountering clinician is the actor who created the initial encounter record (change_sequence = 1 ensures the creation row is used)
        min(updated_by_name) filter (where change_type is null and change_sequence = 1) as encountering_clinician,

        -- BL-019: discharge datetimes are the time the patient was last assigned to each dimension, falling back to the creation row's time if never changed
        to_char({{ to_user_selected_timezone('coalesce(max(datetime) filter (where \'department\' = any(change_type)), min(datetime) filter (where change_type is null))') }}, '{{ var("datetime_format") }}') as discharge_department_datetime,
        to_char({{ to_user_selected_timezone('coalesce(max(datetime) filter (where \'location\' = any(change_type)), min(datetime) filter (where change_type is null))') }}, '{{ var("datetime_format") }}') as discharge_location_datetime,
        to_char({{ to_user_selected_timezone('coalesce(max(datetime) filter (where \'location\' = any(change_type) and location_group_id is distinct from prev_location_group_id), min(datetime) filter (where change_type is null))') }}, '{{ var("datetime_format") }}') as discharge_location_group_datetime
    from encounter_history_consolidated
    group by encounter_id
),

{#- BL-021 (specs/reports/encounter-summary.md): one triage per encounter, the earliest by
    (triage_datetime, id). Tamanu has no unique constraint on triages.encounter_id, so a
    second triage would otherwise duplicate the encounter's row. Earliest mirrors the
    discharges base model, which keeps the earliest discharge for the same reason. -#}
encounter_triages as (
    select
        encounter_id,
        score,
        triage_datetime,
        closed_datetime,
        arrival_mode_id
    from (
        select
            t.encounter_id,
            t.score,
            t.triage_datetime,
            t.closed_datetime,
            t.arrival_mode_id,
            row_number() over (
                partition by t.encounter_id
                order by t.triage_datetime, t.id
            ) as triage_rank
        from {{ partition_ref('triages', network) }} t
        join encounters_in_scope eis
            on eis.encounter_id = t.encounter_id
    ) ranked
    where triage_rank = 1
),

encounter_diagnoses as (
    select
        ed.encounter_id,
        string_agg(
            concat(
                'Name: ', d.name,
                ', Code: ', d.code,
                ', Is primary: ', case when ed.is_primary then 'primary' else 'secondary' end,
                ', Certainty: ', ed.certainty
            ),
            E'\n'
            -- BL-033: name and id break ties, so the list order is deterministic
            order by ed.is_primary desc, ed.datetime asc, d.name, ed.id
        ) as diagnoses,
        string_agg(
            d.code,
            '; '
            order by ed.is_primary desc, ed.datetime asc, d.name, ed.id
        ) as diagnosis_codes
    from {{ partition_ref('encounter_diagnoses', network) }} ed
    join encounters_in_scope eis
        on eis.encounter_id = ed.encounter_id
    join {{ ref('reference_data') }} d
        on d.id = ed.diagnosis_id
    -- BL-015: disproven and error diagnoses are left out
    where ed.certainty not in ('disproven', 'error')
    group by ed.encounter_id
),

-- BL-023 (specs/reports/encounter-summary.md): every prescription on the encounter,
-- discontinued ones included and flagged as such
encounter_prescriptions as (
    select
        ep.encounter_id,
        string_agg(
            concat(
                'Name: ', m.name,
                ', Discontinued: ', case when p.is_discontinued then 'true' else 'false' end,
                ', Discontinuing reason: ', p.discontinuing_reason
            ),
            '' || E'\n' || ''
            -- BL-033: name and id break ties on datetime, so the list order is deterministic
            order by p.datetime, m.name, p.id
        ) as medications
    from {{ partition_ref('encounter_prescriptions', network) }} ep
    join encounters_in_scope eis
        on eis.encounter_id = ep.encounter_id
    join {{ partition_ref('prescriptions', network) }} p
        on p.id = ep.prescription_id
    join {{ ref('reference_data') }} m
        on m.id = p.medication_id
    group by ep.encounter_id
),

encounter_vaccinations as (
    select
        av.encounter_id,
        string_agg(
            concat(
                v.name,
                ', Label: ', sv.label,
                ', Schedule: ', sv.dose_label
            ),
            E'\n'
            order by av.datetime
        ) as vaccinations
    from {{ partition_ref('vaccine_administrations', network) }} av
    join encounters_in_scope eis
        on eis.encounter_id = av.encounter_id
    join {{ ref('vaccine_schedules') }} sv
        on sv.id = av.scheduled_vaccine_id
    join {{ ref('reference_data') }} v
        on v.id = sv.vaccine_id
    -- BL-024 (specs/reports/encounter-summary.md): vaccines given in this encounter only;
    -- the text carries no status, so a NOT_GIVEN record would otherwise read as given
    where av.status = 'GIVEN'
    group by av.encounter_id
),

encounter_procedures as (
    select
        p.encounter_id,
        string_agg(
            concat(
                'Name: ', proc.name,
                    -- BL-006: procedures.date is a date, so it is formatted but not timezone-shifted
                ', Date: ', to_char(p.date, '{{ var("date_format") }}'),
                ', Location: ', loc.name,
                ', Notes: ', p.note,
                ', Completed notes: ', p.completed_note
            ),
            E'\n'
            -- BL-033: name and id break ties on date, so the list order is deterministic
            order by p.date, proc.name, p.id
        ) as procedures
    from {{ partition_ref('procedures', network) }} p
    join encounters_in_scope eis
        on eis.encounter_id = p.encounter_id
    left join {{ ref('reference_data') }} proc
        on proc.id = p.procedure_type_id
    left join {{ partition_ref('locations', network) }} loc
        on loc.id = p.location_id
    group by p.encounter_id
),

{#- BL-012 (specs/reports/encounter-summary.md): what each lab request on the encounter holds, as Tamanu lists it
    (getLabRequestTestAndPanelNames): each panel by name, plus the tests not attributed to a
    panel. From Tamanu 2.66 one request can hold several panels and individual tests, so both
    branches can contribute to the same request; int__lab_test_panel_attribution decides which
    tests a panel covers, including for pre-2.66 requests whose tests were never stamped. -#}
encounter_lab_items as (
    select
        lr.encounter_id,
        lr.collected_datetime,
        ltp.name as item
    from {{ partition_ref('lab_requests', network) }} lr
    join encounters_in_scope eis
        on eis.encounter_id = lr.encounter_id
    join {{ partition_ref('lab_test_panel_requests', network) }} ltpr
        on ltpr.lab_request_id = lr.id
    left join {{ ref('lab_test_panels') }} ltp
        on ltp.id = ltpr.lab_test_panel_id
    where lr.status not in ('cancelled', 'deleted', 'entered-in-error')

    union all

    select
        lr.encounter_id,
        lr.collected_datetime,
        ltt.name as item
    from {{ partition_ref('lab_requests', network) }} lr
    join encounters_in_scope eis
        on eis.encounter_id = lr.encounter_id
    join {{ partition_ref('lab_tests', network) }} lt
        on lt.lab_request_id = lr.id
    join {{ partition_ref('int__lab_test_panel_attribution', network) }} lta
        on lta.lab_test_id = lt.id
        and lta.lab_test_panel_request_id is null
    left join {{ ref('lab_test_types') }} ltt
        on ltt.id = lt.lab_test_type_id
    where lr.status not in ('cancelled', 'deleted', 'entered-in-error')
),

encounter_lab_requests as (
    select
        encounter_id,
        -- item breaks ties within a request, which now routinely contributes several items
        -- with one collected_datetime; alphabetical, as Tamanu lists them
        string_agg(item, '' || E'\n' || '' order by collected_datetime, item) as lab_requests
    from encounter_lab_items
    group by encounter_id
),

notes_raw as (
    {# BL-009: one branch per record_type, rather than a single pass over notes joined on
       coalesce(ir.encounter_id, n.record_id). That coalesce is an expression, so it could
       use no index on notes.record_id at all, and notes is the largest clinical table on a
       hospital deployment -- it was the one aggregate CTE left reading in full after BL-008
       made the encounters scan cheap. Every other one already joins encounters_in_scope on
       a bare encounter_id.

       Split, each branch drives from encounters_in_scope into notes_record_id_idx, a hash
       index and so equality-only, which is all either branch asks of it. No new index is
       needed, hence no Tamanu migration.

       This leans on BL-008 rather than standing beside it: a nested loop is only worth
       planning because the encounters side is now an index scan. Note the scope estimate
       is still wrong and still low, which biases the planner toward that nested loop --
       the right bias for the 7-day default this report ships with. The union is what keeps
       the other option open: a scope set large enough to favour a hash join can still get
       one, which a plan hint would have prevented. #}
    select
        n.id,
        n.datetime,
        n.content,
        n.note_type,
        n.record_type,
        n.record_id,
        n.updated_note_id,
        n.created_datetime
    from {{ partition_ref('notes', network) }} n
    join encounters_in_scope eis
        on eis.encounter_id = n.record_id
    where n.record_type = 'Encounter'

    union all

    {# An imaging request's notes reach the encounter through imaging_requests, on
       imaging_requests_encounter_id.

       Inner join, where the coalesce carried a fallback arm: a note whose record_id
       resolved to no imaging_request was compared against encounter_id directly. The arm is
       reachable -- partition_ref('imaging_requests', network) drops requests belonging to the test patient or
       to a deleted encounter, and their notes took it -- but for it to have returned a row,
       an imaging request id would have to equal an encounter id. AC-011 settles that against
       real ids rather than reasoning about it. #}
    select
        n.id,
        n.datetime,
        n.content,
        n.note_type,
        n.record_type,
        n.record_id,
        n.updated_note_id,
        n.created_datetime
    from {{ partition_ref('notes', network) }} n
    join {{ partition_ref('imaging_requests', network) }} ir
        on ir.id = n.record_id
    join encounters_in_scope eis
        on eis.encounter_id = ir.encounter_id
    where n.record_type = 'ImagingRequest'
),

{# BL-011: each note's current revision, as notes__revision_rank defines it. Ranked across
   both branches before any note_type filter, since a revision can change a note's type. A
   revision stays on its root's record, so the union cannot put one chain in two branches. #}
notes_current as (
    select
        id,
        datetime,
        created_datetime,
        content,
        note_type,
        record_type,
        record_id
    from (
        select
            notes_raw.*,
            {{ notes__revision_rank('notes_raw') }} as revision_rank
        from notes_raw
    ) ranked
    {# BL-032 (specs/reports/encounter-summary.md): a case expression, which the planner
       estimates at half the ranked notes. As a bare equality on the window's output it keeps
       0.5% of them, and the imaging-request notes join then rescans this CTE once per
       imaging request. #}
    where case when revision_rank = 1 then true else false end
),

encounter_notes_deduped as (
    select
        id,
        datetime,
        created_datetime,
        content,
        note_type,
        record_id
    from notes_current
    where
        record_type = 'Encounter'
        -- BL-016: system notes are left out, after the revision ranking
        and note_type != 'system'
),

imaging_request_areas as (
    select
        ir.encounter_id,
        ira.imaging_request_id,
        case
            when ir.imaging_type = 'xRay' then 'X-Ray'
            when ir.imaging_type = 'ctScan' then 'CT Scan'
            when ir.imaging_type = 'ecg' then 'Electrocardiogram (ECG)'
            when ir.imaging_type = 'mri' then 'MRI'
            when ir.imaging_type = 'ultrasound' then 'Ultrasound'
            when ir.imaging_type = 'holterMonitor' then 'Holter Monitor'
            when ir.imaging_type = 'echocardiogram' then 'Echocardiogram'
            when ir.imaging_type = 'mammogram' then 'Mammogram'
            when ir.imaging_type = 'endoscopy' then 'Endoscopy'
            when ir.imaging_type = 'fluroscopy' then 'Fluroscopy'
            when ir.imaging_type = 'angiogram' then 'Angiogram'
            when ir.imaging_type = 'colonoscopy' then 'Colonoscopy'
            when ir.imaging_type = 'vascularStudy' then 'Vascular Study'
            when ir.imaging_type = 'stressTest' then 'Stress Test'
            else ir.imaging_type
        end as imaging_type,
        coalesce(
            string_agg(
                area.name, ', '
                order by area.name
            ),
            string_agg(case
                when n.note_type = 'areaToBeImaged' then n.content
            end, ', '
            order by n.datetime, n.created_datetime, n.id)
        ) as areas_to_be_imaged,
        {# BL-010: created_datetime and id break datetime ties. Two notes recorded in the
           same second otherwise order arbitrarily, so the aggregated string depends on the
           physical order rows arrive in. created_datetime keeps them in the order entered,
           and id settles any remaining tie. #}
        string_agg(case
            when n.note_type = 'other' then n.content
        end, ','
        order by n.datetime, n.created_datetime, n.id) as notes
    from {{ partition_ref('imaging_requests', network) }} ir
    join encounters_in_scope eis
        on eis.encounter_id = ir.encounter_id
    left join {{ partition_ref('imaging_request_areas', network) }} ira
        on ira.imaging_request_id = ir.id
    left join {{ ref('reference_data') }} area
        on area.id = ira.area_id
    -- BL-011: the current revision of each imaging-request note
    left join notes_current n
        on n.record_id = ir.id
        and n.record_type = 'ImagingRequest'
    -- BL-022 (specs/reports/encounter-summary.md): live imaging requests only
    where ir.status not in ('cancelled', 'deleted', 'entered_in_error')
    group by ir.encounter_id, ira.imaging_request_id, ir.imaging_type
),

encounter_imaging_requests as (
    select
        encounter_id,
        string_agg(
            concat(imaging_type, ', Areas to be imaged: ', areas_to_be_imaged, ', Notes: ', notes), '' || E'\n' || ''
        ) as imaging_requests
    from imaging_request_areas
    group by encounter_id
),

{#- BL-029 (specs/reports/encounter-summary.md): materialized, so the aggregate runs once. BL-011's revision filter leaves the
    planner estimating a few rows here, and an inlined aggregate it expects that small is
    re-run for every encounter in scope. -#}
encounter_notes as materialized (
    select
        n.record_id as encounter_id,
        string_agg(concat(
            'Note type: ',
            {{ translate_column_value('NOTE_TYPE_LABELS', 'n.note_type') }},
            ', Content: ', n.content,
            ', Note date: ', to_char({{ to_user_selected_timezone('n.datetime') }}, '{{ var("datetime_format") }}')
        ),
        E'\n'
        order by n.datetime, n.created_datetime, n.id) as notes
    from encounter_notes_deduped n
    group by n.record_id
)

select
    -- BL-001: join keys for an extending caller
    eis.encounter_id,
    eis.patient_id,
    -- patient
    p.display_id,
    p.first_name,
    p.last_name,
    p.date_of_birth,
    p.sex,
    eth.name as ethnicity,
    bt.name as billing_type,
    division.name as division,
    subdivision.name as subdivision,
    village.name as village,
    -- encounter
    eis.start_datetime,
    eis.end_datetime,
    eis.facility,
    eis.reason_for_encounter,
    ec.encounter_type_emergency,
    ec.encounter_type_inpatient,
    ec.encounter_type_outpatient,
    -- discharge
    dd.name as discharge_disposition,
    dp.name as discharge_department,
    lg.name as discharge_location_group,
    l.name as discharge_location,
    ec.discharge_department_datetime,
    ec.discharge_location_group_datetime,
    ec.discharge_location_datetime,
    -- triage: raw component timestamps, so a caller formats the waiting time itself
    t.score as triage_score,
    am.name as triage_arrival_mode,
    t.triage_datetime,
    t.closed_datetime as triage_closed_datetime,
    -- clinicians
    ec.encountering_clinician,
    c.display_name as supervising_clinician,
    -- movement history
    ec.departments,
    ec.department_datetimes,
    ec.location_groups,
    ec.location_group_datetimes,
    ec.locations,
    ec.location_datetimes,
    -- BL-004: the id arrays built by the aggregation, for a caller filtering on them
    ec.department_ids,
    ec.location_group_ids,
    -- clinical aggregates
    ed.diagnoses,
    ed.diagnosis_codes,
    ep.medications,
    ev.vaccinations,
    epr.procedures,
    elr.lab_requests,
    eir.imaging_requests,
    en.notes

from encounters_in_scope eis
join {{ ref('patients') }} p
    on p.id = eis.patient_id
join {{ partition_ref('locations', network) }} l
    on l.id = eis.location_id
join {{ partition_ref('departments', network) }} dp
    on dp.id = eis.department_id
left join {{ partition_ref('location_groups', network) }} lg
    on lg.id = l.location_group_id
left join {{ ref('users') }} c
    on c.id = eis.clinician_id
-- BL-013: inner join -- an encounter with no resolved history row is not reported
join encounter_changes ec
    on ec.encounter_id = eis.encounter_id
left join encounter_triages t
    on t.encounter_id = eis.encounter_id
left join {{ partition_ref('discharges', network) }} d
    on d.encounter_id = eis.encounter_id
left join {{ ref('patient_additional_data') }} pad
    on pad.patient_id = eis.patient_id
left join {{ ref('reference_data') }} eth
    on eth.id = pad.ethnicity_id
left join {{ ref('reference_data') }} village
    on village.id = p.village_id
left join {{ ref('reference_data') }} bt
    on bt.id = eis.patient_billing_type_id
left join {{ ref('reference_data') }} division
    on division.id = pad.division_id
left join {{ ref('reference_data') }} subdivision
    on subdivision.id = pad.subdivision_id
left join {{ ref('reference_data') }} am
    on am.id = t.arrival_mode_id
left join {{ ref('reference_data') }} dd
    on dd.id = d.disposition_id
left join encounter_diagnoses ed
    on ed.encounter_id = eis.encounter_id
left join encounter_prescriptions ep
    on ep.encounter_id = eis.encounter_id
left join encounter_vaccinations ev
    on ev.encounter_id = eis.encounter_id
left join encounter_procedures epr
    on epr.encounter_id = eis.encounter_id
left join encounter_lab_requests elr
    on elr.encounter_id = eis.encounter_id
left join encounter_imaging_requests eir
    on eir.encounter_id = eis.encounter_id
left join encounter_notes en
    on en.encounter_id = eis.encounter_id
-- BL-005, BL-028: every parameter() filter is in the scope CTE, so there is no outer `where`
-- BL-003: no `order by` here -- a caller wraps this in a subquery, where ordering is
-- not guaranteed to survive, so the caller applies its own

{% endmacro %}
