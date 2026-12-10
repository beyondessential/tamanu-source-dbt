# dbt Model Spec: `clinical__procedure_occurrence` (canonical definition)

## Identity

| Field | Value |
|---|---|
| **Name** | `clinical__procedure_occurrence` |
| **Type** | dbt model (canonical definition) |
| **Layer** | `clinical` |
| **Materialisation** | env-aware -- `view` in the production bundle (`reporting_*`), `table` on the replica (`analytics_*`) |
| **Status** | `implemented` |
| **Owner** | Maui team |
| **Repo** | `tamanu-source-dbt` |

The OMOP-lite `PROCEDURE_OCCURRENCE` domain. One row per recorded procedure or imaging
request, unioned from two sources: `bases/procedures` and `bases/imaging_requests`. OMOP has
no dedicated domain for medical imaging: the CDM specification describes
`PROCEDURE_OCCURRENCE` as covering "activities or processes ordered by, or carried out by, a
healthcare provider on the patient with a diagnostic or therapeutic purpose," and by the
Standardized Vocabulary's own domain assignment an imaging study is classified under
Procedure, not a separate domain -- confirmed directly by OHDSI's own Medical Imaging
Working Group: "the OMOP CDM currently represents images as only imaging procedures" (their
proposed extension, adding dedicated `Image_occurrence`/`Image_feature` tables, exists
precisely because this is a known limitation of the CDM as it stands). Imaging carries no
quantitative result, so it does not belong in `MEASUREMENT` either.

## Purpose

**What this artefact measures.** One row per recorded procedure or imaging request, in
OMOP `PROCEDURE_OCCURRENCE` shape: native id PK, the type as recorded, a single event
timestamp, and the person/visit/provider foreign keys that anchor it in the OMOP graph.
`procedure_type_source_value` says which of the two sources a row came from.

**Clinical context.** Tamanu records a procedure as `procedures` (date, location,
completion flag, a reference-data procedure type) and an imaging study as `imaging_requests`
(a distinct object with its own lifecycle -- `pending -> in_progress -> completed`, or
`-> cancelled`). Both are, in OMOP terms, procedures: an act carried out on a patient with a
diagnostic or therapeutic purpose. Neither produces a discrete measured value on its own, so
neither belongs in `MEASUREMENT`.

**One table, two branches (BL-001).** Procedures and imaging requests share one model,
distinguished only by `procedure_type_source_value`: both are "this act happened, here, at
this time, done/ordered by this person," differing only in what a code/name pair means and
where the source data lives. A consumer wanting all clinical procedure activity reads one
model; a consumer wanting one branch filters on `procedure_type_source_value`.

**Who reads it.** `metric__procedure` (general, all settings) consumes the procedure branch
today; see § Consumers for the full list, including models still in development.

## Grain

**One row per procedure or imaging request.** `bases/procedures.id` and
`bases/imaging_requests.id` are each unique within their own source table and drawn from
disjoint UUID spaces, so their union cannot collide -- `procedure_occurrence_id` stays
unique across both branches without qualification.

## Output schema

| Column | Type | Notes |
|---|---|---|
| `procedure_occurrence_id` | varchar(255) | `procedures.id` or `imaging_requests.id`. Native id PK -- no remap to OMOP integer ids (D1) |
| `person_id` | varchar(255) | Reached through the encounter (both branches). FK to `clinical__person.person_id` |
| `procedure_date` | date | Date component of `procedure_datetime` |
| `procedure_datetime` | timestamp | When performed (procedure branch, BL-006), or when requested -- not completed -- (imaging branch, BL-002) |
| `procedure_type_concept_id` | integer | Constant `32817` ("EHR administrative record") for both branches -- provenance, not what kind of act this is |
| `procedure_type_source_value` | text | `'procedure'` or `'imaging request'` -- the branch discriminator (BL-001) |
| `provider_id` | varchar(255) | Who performed it (procedure branch), or who requested it -- not who completed it -- (imaging branch, BL-003). FK to `ref__provider.provider_id` |
| `visit_occurrence_id` | varchar(255) | The encounter. FK to `clinical__visit_occurrence.visit_occurrence_id` |
| `visit_detail_id` | varchar(255) | The encounter segment the event happened in, as-of its own timestamp (BL-005). Nullable, per the CDM. FK to `clinical__visit_detail.visit_detail_id` |
| `location_id` | varchar(255) | The row's own location, raw. Deprecated and effectively unpopulated for imaging -- superseded by `imaging_requests.location_group_id` (BL-004) |
| `procedure_source_value` | text | Reference-data code (procedure branch), or raw Tamanu `imaging_type` (imaging branch) |
| `procedure_source_name` | text | Reference-data name (procedure branch), or the modality's label from `map__imaging_type`, falling back to the raw code (imaging branch) |
| `is_completed` | boolean | The row's own completion flag or status, never NULL. For imaging, `false` covers `pending`/`in_progress`/`cancelled` alike -- not just "not yet done" (BL-002) |

`procedure_concept_id`/`procedure_source_concept_id` (OMOP standard SNOMED/CPT) are **not**
emitted -- deferred to the future `vocab__` layer, the same convention
`clinical__condition_occurrence` uses for `condition_concept_id`.

## Business logic

- **BL-001 (one table, two branches, one discriminator):** the imaging branch is a
  `union all`, not a new model -- see § Purpose. `procedure_type_source_value` is the only
  new column the addition requires; every existing column keeps its meaning for the
  procedure branch unchanged.

  **Consumer contract.** This model has no default branch. Any consumer reading it must
  filter on `procedure_type_source_value` to scope to one branch, or explicitly intend both
  -- there is no implicit scoping to fall back on. `metric__procedure` does this with
  `where procedure_type_source_value = 'procedure'`.
- **BL-002 (imaging carries no completion-side fact, and only a two-way status):** the
  imaging branch does not join `imaging_results` at all. `procedure_datetime` is
  `imaging_requests.datetime` (the request), and `is_completed` is
  `imaging_requests.status = 'completed'` -- the record's own recorded status, not a fact
  derived from whether a result exists.

  `status` values `'deleted'` and `'entered_in_error'` are excluded from this branch
  entirely (not merely relabelled) -- `'entered_in_error'` in particular asserts the event
  never happened, so it does not belong as a procedure occurrence, the same reasoning
  `clinical__drug_exposure`'s vaccination branch excludes `RECORDED_IN_ERROR`.
  `'cancelled'` is kept: a cancelled request was genuinely ordered, which is enough to
  belong here even though it did not go on to happen. That leaves three status values in
  this model -- `'pending'`, `'in_progress'`, `'cancelled'` -- all folding into
  `is_completed = false`, indistinguishable from one another by this column alone. A
  consumer needing to tell a still-open request apart from a cancelled one, or needing the
  completion timestamp, turnaround time, or the full status lifecycle, reads
  `bases/imaging_requests`/`bases/imaging_results` directly, the same way
  `metric__imaging_request` does; this model does not carry those facts.
- **BL-003 (provider is the point of origin, not completion):** the imaging branch's
  `provider_id` is `requested_by_id`, mirroring `procedure_datetime`'s own request-time
  anchor (BL-002) -- consistent within the row rather than mixing a request-side timestamp
  with a completion-side clinician.
- **BL-004 (location is raw for both branches -- and deprecated for imaging):** neither
  branch resolves a facility -- `location_id` is the row's own value, untranslated. The
  procedure branch's is understood to be reliable (it exists to capture a procedure
  performed somewhere other than the ward). The imaging branch's is carried on the same
  basis for consistency, but it is not merely unreliable -- `imaging_requests.location_id`
  is a deprecated column in Tamanu, superseded by `location_group_id`: the application ships
  a dedicated one-time command (`migrateImagingRequestsToLocationGroups`) that backfills
  `location_group_id` from any pre-existing `location_id` value, and the current imaging
  request UI has no field that writes `location_id` at all. `location_group_id` itself
  turned out not to be a safe fallback either -- confirmed against a real replica, it was
  NULL for every real clinic-scoped imaging request. `metric__imaging_request` resolves
  facility a third way instead: via the `clinical__visit_detail` segment active at the
  request's own time, using that segment's own location -- the same segment it already
  computes for its own outpatient-scope filter, so no join beyond `bases/locations` is
  needed. AC-007 protects `location_id` itself (this column) with a `warn`-severity
  `relationships` check, so a populated-but-invalid value is visible without requiring the
  column be filled.

- **BL-005 (the segment the event happened in):** `visit_detail_id` names the
  `clinical__visit_detail` segment active at the event's own `procedure_datetime`. The CDM
  carries both this and `visit_occurrence_id` on `PROCEDURE_OCCURRENCE`, and its own field
  description gives precisely this case: *"if the Person was in the ICU at the time of the
  Procedure the VISIT_OCCURRENCE record would reflect the overall hospital stay and the
  VISIT_DETAIL record would reflect the ICU stay during the hospital visit."* Deriving it
  from dates is sanctioned there too -- the CDM's ETL note for `visit_occurrence_id` ("if a
  PROCEDURE_DATE occurs within the start and end date of a Visit it is a valid ETL choice to
  choose the VISIT_OCCURRENCE_ID from the Visit that subsumes it") is extended to this
  column by "same rules apply."

  Resolved here rather than per consumer. Both branches use the same rule because both are
  point-in-time events, so exactly one segment holds each -- unlike
  `clinical__condition_occurrence`, where a diagnosis stays valid for the remainder of the
  encounter and therefore has no single segment to name.

  **The rule.** The latest segment whose `visit_detail_start_datetime` is at or before
  `procedure_datetime`. Where the event predates every segment of its encounter -- a
  data-timing artifact rather than a real ordering, since the event genuinely belongs to
  that encounter -- it is clamped to the earliest segment instead, so it resolves rather
  than going unattributed. The join carries no timestamp condition; the ordering picks the
  as-of segment where one qualifies and falls back to the earliest otherwise.

  **Tie-breaks are split by branch.** Among segments sharing a start datetime (a zero-length
  segment, which `clinical__visit_detail` BL-002 documents as possible), the as-of branch
  takes the last and the clamp branch the first, matching the
  `(visit_detail_start_datetime, visit_detail_id)` order `clinical__visit_detail` chains its
  own segments by. A single shared direction would be correct for only one of the two.

  **Nullable.** The join is a left join: `clinical__visit_detail` excludes an encounter whose
  `encounter_type` is absent from `map__omop_visit_type` (its own BL-003), so the segment can
  genuinely fail to resolve. The CDM makes `visit_detail_id` optional for this reason, so such
  an event is emitted with a NULL FK rather than dropped. AC-008 is a `relationships` check,
  which only validates populated values.

- **BL-006 (when a procedure was performed):** `procedure_datetime` is `procedures.date` plus
  `start_time`. `bases/procedures` falls `start_time` back to the time of day in `date`, which
  holds a full timestamp -- Tamanu's form saves it with the start time -- so an untimed procedure
  keeps its own time of day rather than falling to midnight, which would place it before every
  segment of an encounter that began that day.

  This is what Tamanu records. The web form saves `date` and `start_time` as the same value, and
  a procedure created from a procedure survey response carries `date` -- the time it was created
  -- with no `start_time`. `start_time` therefore always holds a time of day, and
  `ds__procedures` measures a procedure's duration from it wherever an end time was recorded.
## Acceptance criteria

| ID | Criterion | Implements | Test type |
|---|---|---|---|
| AC-001 | `procedure_occurrence_id` is `not_null` and `unique` | grain | dbt `not_null` + `unique` |
| AC-002 | Every `person_id` exists in `clinical__person.person_id` | -- | dbt `relationships` |
| AC-003 | Every `visit_occurrence_id` exists in `clinical__visit_occurrence.visit_occurrence_id` | -- | dbt `relationships` |
| AC-004 | Every non-null `provider_id` exists in `ref__provider.provider_id` | BL-003 | dbt `relationships` |
| AC-005 | `procedure_date`/`procedure_datetime` are `not_null` | -- | dbt `not_null` |
| AC-006 | `procedure_type_source_value` is `not_null` and one of `procedure`, `imaging request` | BL-001 | `not_null` + `accepted_values` |
| AC-007 | Every non-null `location_id` exists in `locations.id` | BL-004 | dbt `relationships` (`warn`) |
| AC-008 | Every non-null `visit_detail_id` exists in `clinical__visit_detail.visit_detail_id` | BL-005 | dbt `relationships` |
| AC-009 | The as-of match, the first-segment clamp, a NULL FK where no segment resolves, and the imaging branch resolving by the same rule | BL-005 | unit test (`test_clinical__procedure_occurrence_visit_detail_resolution`) |
| AC-010 | `start_time` falls back to `date`'s own time where no start time was recorded, and a recorded start time stands | BL-006 | `unit_test` (`test_procedures_start_time_fallback`, on `bases/procedures`) |

## Registry entry

None. `clinical__` models are canonical clinical facts, not indicators or derived elements --
only `metric__`/`derived__` artefacts get a `metric_definitions` row.

## Dependencies

| Ref | Layer | Role |
|---|---|---|
| `procedures` | `bases/` | Procedure branch: date, location, clinician, completion, type FK |
| `imaging_requests` | `bases/` | Imaging branch: requested date, location, requesting clinician, status, modality (BL-002, BL-003) |
| `encounters` | `bases/` | Person (`patient_id`) anchor, both branches |
| `reference_data` | `bases/` | Procedure type code/name (procedure branch only -- imaging has no reference-data lookup) |
| `clinical__person` | `clinical/` | `person_id` FK target |
| `clinical__visit_occurrence` | `clinical/` | `visit_occurrence_id` FK target |
| `clinical__visit_detail` | `clinical/` | Segment resolution and `visit_detail_id` FK target (BL-005) |
| `ref__provider` | `ref/` | `provider_id` FK target |

## Consumers

| Consumer | Use |
|---|---|
| `metric__procedure` | Procedure metric (procedure branch), carrying encounter_type so a consumer scopes to one setting |
| `metric__imaging_request` | Imaging request metric (imaging branch), carrying encounter_type the same way |
| `metric__ed_imaging_request` | Emergency-scoped imaging request metric (imaging branch) |

Any consumer here must filter `procedure_type_source_value` per the consumer contract in
BL-001.

## Open questions

- **OQ-1:** `procedure_concept_id` (standard SNOMED/CPT) awaits the `vocab__` layer to map
  the retained source values, for both branches.
- **OQ-2:** `imaging_requests.location_id` is deprecated (BL-004), and its would-be successor
  `location_group_id` turned out to be unreliable too (BL-004) -- `metric__imaging_request`
  resolves facility a third way, via the active `clinical__visit_detail` segment's own
  location, entirely outside this model. Worth revisiting if a second consumer needs the
  same resolution and duplicating that segment-join becomes a real cost -- for now each
  consumer computes it itself.

## Change log

| Date | Author | Change |
|---|---|---|
| ~2026-08 | Maui team | Initial (`procedures` only) |
| 2026-09 | @gagank16 | Added the imaging branch and `procedure_type_source_value` discriminator |
| 2026-09-28 | Maui team | BL-006: `bases/procedures` falls an untimed procedure's `start_time` back to `date`'s own time, so it no longer lands at midnight and resolves to the segment it was performed in |
| 2026-12-10 | Maui team | The imaging branch's `procedure_source_name` comes from `map__imaging_type` (MAUI-7310) |
