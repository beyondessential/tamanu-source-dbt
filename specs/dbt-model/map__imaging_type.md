# dbt Model Spec: `map__imaging_type`

## Purpose

`map__imaging_type` gives each Tamanu imaging type code the label the deployment shows for it in
Tamanu, so reports, datasets and metrics name an imaging type the way clinicians see it. The
labels come from the deployment's `imagingTypes` setting. A code the setting does not label falls
back to a standard label, and consumers fall back to the raw code when neither exists.

## Identity

| Field | Value |
|---|---|
| **Name** | `map__imaging_type`, and its input base model `imaging_type_settings` |
| **Type** | dbt model |
| **Layer** | `map__` (input: `bases/`) |
| **Materialisation** | `view` (both) |
| **Status** | `implemented` |
| **Owner** | Maui team |
| **Linear issue** | [MAUI-7310](https://linear.app/bes/issue/MAUI-7310/show-imaging-types-in-reports-with-the-labels-each-deployment-sets-in) |
| **Repo** | `tamanu-source-dbt` |
| **Created** | 2026-12-09 |
| **Last updated** | 2026-12-10 |

## App parity

| Field | Value |
|---|---|
| **App calculation** | `getImagingRequestType` (`packages/web/app/utils/getImagingRequestType.js` in `tamanu`): `imagingTypes[imagingType]?.label`, else `Unknown` |
| **Branches mirrored** | BL-003 (the setting's label). Where the app shows `Unknown`, this model gives a standard label (BL-004) and consumers the raw code (BL-007) |
| **Reconciliation** | AC-006 |
| **Other surfaces** | `ds__imaging_requests`, `clinical__procedure_occurrence`, `metric__imaging_request`, `metric__ed_imaging_request` and the encounter summary reports, all reading this model |

## Grain

**One row per:** imaging type code that the deployment's setting labels or the standard list
names.

## Inputs

| Reference | Columns used | Why |
|---|---|---|
| `{{ source('tamanu', 'settings') }}` (in `imaging_type_settings` only) | `key`, `value`, `scope`, `facility_id`, `deleted_at` | The deployment's `imagingTypes` setting, stored one row per type as `imagingTypes.<code>.label` with a JSON string value |
| `{{ ref('imaging_type_settings') }}` (in `map__imaging_type`) | `imaging_type`, `label` | The deployment's labels |

## Output schema

`imaging_type_settings`

| Column | Type | Description | Tests |
|---|---|---|---|
| `imaging_type` | text | Imaging type code | none (base model) |
| `label` | text | The deployment's label for it | none (base model) |

`map__imaging_type`

| Column | Type | Description | Tests |
|---|---|---|---|
| `imaging_type` | text | Imaging type code, as `imaging_requests.imaging_type` stores it | `not_null`, `unique` |
| `label` | text | Label to show for the imaging type | `not_null` |
| `label_source` | text | `setting` or `standard` | `not_null`, `accepted_values` |

## Business logic

- **BL-001:** `imaging_type_settings` exposes only `settings` rows whose key is
  `imagingTypes.<code>.label`, so no other setting reaches the reporting schema.
- **BL-002:** `imaging_type_settings` reads rows at `global` scope with no facility and not
  soft-deleted.
- **BL-003:** A code the setting labels takes the setting's label, as stored.
- **BL-004:** A code the setting does not label takes its label from the standard list held in
  `map__imaging_type`, which names every value of Tamanu's `IMAGING_TYPES`.
- **BL-005:** A setting label that is empty or only whitespace counts as no label.
- **BL-006:** `label_source` is `setting` for a label from BL-003 and `standard` for one from
  BL-004.
- **BL-007:** Every consumer left-joins `map__imaging_type` on the code and shows the raw code
  where no row matches.
- **BL-008:** Every model that shows an imaging type label reads it from `map__imaging_type`,
  and `imaging_type__label` is removed.

Standard list (BL-004):

| Code | Label | Code | Label |
|---|---|---|---|
| `angiogram` | Angiogram | `mammogramScreen` | Mammogram (screening) |
| `cArm` | C-arm | `mri` | MRI |
| `colonoscopy` | Colonoscopy | `orthopantomography` | Orthopantomography |
| `ctScan` | CT Scan | `stressTest` | Stress Test |
| `ecg` | ECG | `ultrasound` | Ultrasound |
| `echocardiogram` | Echocardiogram | `vascularStudy` | Vascular Study |
| `endoscopy` | Endoscopy | `xRay` | X-Ray |
| `fluroscopy` | Fluroscopy | `xRayPortable` | X-ray (portable) |
| `holterMonitor` | Holter Monitor | | |
| `mammogram` | Mammogram | | |
| `mammogramDiag` | Mammogram (diagnostic) | | |

## Acceptance criteria

| ID | Criterion | Implements | Test |
|---|---|---|---|
| AC-001 | A settings row with any other key, a facility, a non-global scope or a deletion does not appear in `imaging_type_settings`. | BL-001, BL-002 | Unit test `test_imaging_type_settings_filters` |
| AC-002 | A code the setting labels has the setting's label and `label_source` `setting`. | BL-003, BL-006 | Unit test `test_map__imaging_type_labels` |
| AC-003 | A code with no setting row, or a blank label, has the standard label and `label_source` `standard`. | BL-004, BL-005, BL-006 | Unit test `test_map__imaging_type_labels` |
| AC-004 | `imaging_type` is unique and not null, and `label` is not null. | BL-003, BL-004 | `ac_004_map__imaging_type_*` schema tests |
| AC-005 | An imaging request takes its code's label from this model, and shows its raw code where the code has no row. | BL-007 | Unit tests `test_clinical__procedure_occurrence_visit_detail_resolution` (label and raw code) and `test_enc_summary_imaging_notes` (label) |
| AC-006 | On a deployment with the setting, every label the model gives a code in the setting equals the label Tamanu shows for it. | BL-003 | Reconciliation on a deployment clone, recorded on the PR |
| AC-007 | No model or macro references `imaging_type__label`. | BL-008 | `grep` in the PR's test plan |

## Lineage

```
settings ──► imaging_type_settings ──► map__imaging_type ──┬──► ds__imaging_requests (+ sensitive copies)
                                                           ├──► clinical__procedure_occurrence (+ sensitive copies)
                                                           │      └──► metric__imaging_request, metric__ed_imaging_request
                                                           └──► encounter_summary_core ──► encounter summary reports
```

## Change log

| Date | Author | Change |
|---|---|---|
| 2026-12-09 | Maui team | Initial draft (MAUI-7310) |
| 2026-12-10 | Maui team | Implemented (MAUI-7310) |
