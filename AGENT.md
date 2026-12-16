@./.maui/knowledge/AGENT.base.md
@./.maui/knowledge/standards/git-conventions.md
@./.maui/knowledge/standards/sql-conventions.md
@./.maui/knowledge/standards/dbt-conventions.md
@./.maui/knowledge/standards/dbt-metadata.md
@./.maui/knowledge/standards/tamanu-dbt-conventions.md
@./.maui/knowledge/standards/parallel-agents.md
@./.maui/knowledge/standards/sdd-conventions.md
@./.maui/knowledge/standards/testing-conventions.md

---

## Repository: tamanu-source-dbt

Mono-repo for Tamanu and Tupaia reporting. Provides source base models for `data-staging` and deployment-specific `tamanu-dbt-*` repos.

## Postgres version floor

Models may use Postgres 12+ syntax. `int__emergency_visits` declares a CTE `not materialized`
(the only use of it in `models/`), which a pre-12 server rejects at parse time — that fails
`dbt parse` for the whole project, not just that model. The `dbt unit tests` job in
`.github/workflows/checks.yml` creates every model as a view on Postgres 12 against an empty copy
of the Tamanu schema, so a model using syntax or a function newer than 12 fails the pull request
(`specs/testing/model-postgres-compatibility.md`).

## Change log base models

Change log base models extract from `{{ source('logs__tamanu', 'changes') }}` and must filter out test patient data. The pattern varies by how close the entity is to the patient:

**Direct patient entity** (e.g. `patient_additional_data_change_logs`): `record_id` is the patient ID, so use the `base_history_from_log` macro and filter inline:

```sql
with filtered_changes as (
    {{ base_history_from_log('patient_additional_data') }}
        and record_id != '{{ var("test_patient") }}'
)
```

**Patient-adjacent entity** (e.g. `outpatient_appointments_change_logs`): filter on `patient_id` extracted from the historical `record_data` snapshot. This preserves change logs for soft-deleted records and reflects the patient association at the time of the change:

```sql
from {{ source('logs__tamanu', 'changes') }} c
where c.table_name = 'appointments'
    and c.record_deleted_at is null
    and (c.record_data ->> 'patient_id') != '{{ var("test_patient") }}'
```

**Encounter-adjacent entity** (e.g. `invoices_change_logs`): join through the entity to encounters to reach the patient:

```sql
from {{ source('logs__tamanu', 'changes') }} c
join {{ source('tamanu', 'invoices') }} i on i.id = c.record_id
    and i.deleted_at is null
join {{ source('tamanu', 'encounters') }} e on e.id = i.encounter_id
    and e.deleted_at is null
    and e.patient_id != '{{ var("test_patient") }}'
where c.table_name = 'invoices'
    and c.record_deleted_at is null
```

Always filter `c.record_deleted_at is null` regardless of pattern.

## `meta` and `tags` sit under `config:`

On every model, seed, snapshot, source, source table and column, `meta` and `tags` go inside
the `config:` block, never as top-level properties. dbt 2.0 reads them nowhere else, and dbt 1.x
accepts the top-level spelling without a deprecation, so `dbt parse` cannot catch it.
`scripts/tests/test_property_layout.py` does, in CI. The manifest is the same either way, so the
data platform and tupaia-data-product, which read `node.meta` and `column.meta`, are unaffected.

## Standard and sensitive network models

A facility is in the partition of its sensitive network, or in the standard partition when it
belongs to none. The rules are in `specs/dbt-model/sensitive-facility-partition.md`.

- A partitioned model's body is a macro taking `network`: `none` for the standard partition, or
  a sensitive network's code. The standard model calls it with `network=none`. A plain report
  starts with `{%- set network = none -%}` instead.
- Inside a body, read another partitioned model with `partition_ref('<model>', network)`,
  never a hard-coded sensitive name, and never filter on `sensitive_network_id` yourself.
  A model that reads every partition uses `every_partition('<model>', [columns])`. Both are
  in `macros/sensitive_networks.sql`.
- A deployment lists its networks by `sensitive_networks.code` in the `sensitive_networks`
  var and runs `scripts/generate_sensitive_network_models.py`, which writes each network's
  models, property files and report configs into its own repo.
- This repo carries one fixture network, `example`, in the `sensitive/` folders. Never edit
  those files: change the standard model or its macro, then run
  `python scripts/generate_sensitive_network_models.py --networks example`. CI fails on drift.
- The fixture models are enabled only when `example` is listed. CI, `make check` and
  `.sqlfluff` list it, and CI also parses with no network listed, to catch a standard model
  that refs a network's model. A unit test that mocks a fixture model sets
  `config: enabled: "{{ 'example' in var('sensitive_networks', []) }}"`.

## Base model conventions

- All base model `.yml` files require a domain-specific `config.tags` — use the tag that matches the entity type: `clinical` (clinical entities), `reference` (reference/lookup data), `log` (change log models), `administration` (admin entities), `patient` (patient-specific models)
- Do not add `data_tests` to base model `.yml` files — tests are already defined on source models and would run twice
- Base models reference source tables with `{{ source('tamanu', 'table_name') }}` directly
- Dataset macros must use `ref()` to reference base models, never `source()` directly
- If a source table has no base model yet, create one before referencing it in a dataset macro

## Macro folder layout

Macros that wrap a model layer live in `macros/<layer>/`, mirroring `models/<layer>/`:

- `macros/bases/` — utilities used by base models (e.g. `base_history_from_log`, `get_metadata_from_changes`)
- `macros/datasets/` — `<entity>_dataset(network)` macros materialised by `ds__<entity>` and each sensitive network's `ds__sn_<network>_<entity>`
- `macros/intermediate/` — utilities used by models under `models/intermediate/`
- `macros/reports/` — `<report>_report(...)` macros called by SQL files under `models/reports/sql/{standard,sensitive}/`

Cross-cutting utilities (`datetime.sql`, `translations.sql`, `parameter.sql`, etc.) stay at the top of `macros/`. A shared SQL fragment used across more than one layer belongs there too, not in whichever layer folder happened to need it first — `invoice_item_amounts.sql` is the precedent. A macro owned by a single layer sits beside its callers in that layer's folder.

Naming: `<entity>_dataset` in `macros/datasets/`, `<report>_report` in `macros/reports/`, and `<entity>_core` for a body macro shared by a dataset and a report. For *when* to reach for each of these — and when a plain `ref()` is the right answer instead — see "Reuse: picking a sharing mechanism" in [`dbt-conventions.md`](.maui/knowledge/standards/dbt-conventions.md). Word order between a report macro and its dataset is not always consistent — `encounter_invoice_audit_report` reads `ds__encounter_invoices`, and `audit_outpatient_appointments_report` pairs with `outpatient_appointments_audit_dataset`. Match the existing name of whatever you are extending rather than inventing a regular form.

## Documentation (doc blocks)

Column descriptions are defined once in `models/sources/<table>.md` and reused throughout the model hierarchy via `{{ doc('key') }}`:

- `models/sources/<table>.md` — defines `{% docs table__<table> %}` and `{% docs <table>__<column> %}` blocks
- Base model `.yml` files reference these with `{{ doc('table__<table>') }}` (description) and `{{ doc('<table>__<column>') }}` (column descriptions)
- Dataset `.yml` files reference the same source-layer doc blocks for columns they expose

Generic doc blocks (e.g. `generic__id`, `generic__visibility_status`) are in `models/sources/generic.md`.

`models/sources/` and `models/logs/` are copied from Tamanu's `database/model/` and cleared by `scripts/refresh_tamanu_source.py` on every upgrade, so never add a doc block there. A block for a column a base model derives goes in `models/bases/<model>.md`, or `models/bases/generic.md` when several bases share it.

Never write inline descriptions in `.yml` files when a `{{ doc() }}` reference exists — always prefer the reusable doc block.

## What reaches the reporting schema

The compiled bundle gives a model a `reporting` view when it sits in a `bases`, `clinical` or
`surveys` folder, in this package or a deployment's, or when a report or one of those models
reads it. Any other model, such as a metric or dataset only Tupaia reads, gets no view. Tag a
model `reporting_schema` to give it a view with no reader. `reporting_schema_nodes()` in
`scripts/utils/report_utils.py` applies the rule.

## Reports

Reports live under `models/reports/` and are organised into two categories:

- `standard/` — the reports written by hand, covering standard facilities
- `sensitive/` — generated copies of the partitioned standard reports for the fixture sensitive network

The naming convention is:
- Standard: `<name>.sql` / `<name>.json`
- A sensitive network's copy: `sensitive-<network>-<name>.sql` / `sensitive-<network>-<name>.json`

To give a report sensitive network copies, make the standard report partitioned (see "Standard and sensitive network models") and run the generator. Never write a sensitive report by hand.

File naming conventions:
- Patient-level data: `<description>-line-list.sql`
- Aggregated/summary data: `<description>-summary.sql` or `<description>-summary-by-<grouping>.sql`

Each report has a matching config in `models/reports/config/standard/` or `models/reports/config/sensitive/`.

When a partitioned report has non-trivial SELECT/WHERE logic, hold it in a macro at `macros/reports/<name>.sql` parameterised on `network`, and reduce the SQL file to a single `{{ <name>_report(network=none) }}` call. The macro reads its dataset through `partition_ref()`. See `admissions_line_list_report` for the pattern.

Most reports need nothing beyond a plain `ref()` — see "Reuse: picking a sharing mechanism" in [`dbt-conventions.md`](.maui/knowledge/standards/dbt-conventions.md) before reaching for a macro. In particular, `encounter_summary_report` is **not** an example of the pattern above: it has no dataset and builds directly off base models.

Never edit `list_tamanu_reports.md` — it is auto-generated by `scripts/list_tamanu_reports.py`.
Run the script and commit the result in any PR that adds, removes or changes a report config;
CI fails on drift.

## Translation system

- Source: `csv/report_translations_standard.csv` → generates `macros/default_translations.sql`
- Usage: `{{ translate_label('field_name') }}` — auto-prefixes with `report.reporting.`
- Label conventions: sentence casing (e.g. "Patient name"), concept prefixes (e.g. `patient_name`, not `name`)
- Run `python scripts/generate_translation_macro.py` if the CSV changes
- A report model's column names are its translated labels, so a unit test fixture
  asserting report output names the standard label literally. Fixtures render without the
  macro namespace, so `translate_label()` cannot be called in a `given` or `expect` block.
  A deployment that localises one of those columns excludes this package's unit tests from
  its own runs; the fixture is not parameterised to follow it

## Metric definitions registry

The canonical metric/derived-element registry follows the same generation
pattern as translations so it ships as a **view** in the compiled production
bundle rather than a seed table:

- Source: `csv/metric_definitions.csv` → generates `macros/metric_definitions.sql`
  (the `get_metric_definitions()` macro emitting an inline `values` relation)
- Model: `models/metric_definitions.sql` is a thin view calling the macro;
  consume it everywhere via `{{ ref('metric_definitions') }}`
- Run `python scripts/generate_metric_definitions_macro.py` if the CSV changes
- `macros/metric_definitions.sql` is auto-generated — never edit it directly
- Deployment-specific variants live in
  `tamanu-dbt-<deployment>/csv/metric_definitions_<deployment>.csv` and are
  merged in by the generation script (keyed on `metric_id`)

## WHO DAK element dictionaries and question maps

`tupaia-data-product` generates each WHO DAK domain's element dictionary and question map and
owns them (maui-team D12). This repo carries copies for the domains whose models a branch has:

- Source: `csv/who_dak/map__who_dak_<domain>_{elements,questions}.csv`, byte-identical copies of
  the files of the same name in `tupaia-data-product` `tamanu/who-dak/<domain>/`. Never edit them
  here; copy them across again
- Models: `models/maps/who_dak/map__who_dak_<domain>_*.sql`, views over a values list generated
  by `python scripts/generate_who_dak_maps.py`, so they reach a deployment without `dbt seed`.
  Never edit them directly; CI fails on drift
- A `who_dak` model reads an answer's DAK element by joining `map__who_dak_<domain>_questions` on
  survey id and question code, and never derives a question code from an element id
- A change to a copy goes onto every supported branch carrying that domain's models

## Running commands

Run project commands through the secrets runner, `uv run python .maui/scripts/with_secrets.py
-- <cmd>`. It loads the DB credentials plus `DBT_PROFILES_DIR` from the sources in
`secret-sources.ini` for that command only (so no `--profiles-dir` flag is needed). Run
`dbt deps` through it once first. If it reports a locked vault, ask the developer to run the
command themselves in an interactive terminal; never unlock it yourself, and never suggest
exporting `BW_SESSION` — that hands out standing whole-vault access the script is built to
avoid. Where a developer still keeps a `.env`, the legacy `uv run --env-file .env <cmd>` works
the same way. See README § Local development.

## Pre-commit checklist

```bash
# with no .env present, needs Docker (make db-up) and uses the committed .env.local, so no
# credentials. A real .env takes precedence and runs every dbt test unscoped. Runs pytest
# scripts/tests, sqlfluff lint, the dbt tests and the validators.
make check
uv run python .maui/scripts/with_secrets.py -- sqlfluff fix .
uv run python .maui/scripts/with_secrets.py -- dbt test
uv run python .maui/scripts/with_secrets.py -- python scripts/validate_report_configs.py
uv run python .maui/scripts/with_secrets.py -- python scripts/check_translations.py
# if csv/report_translations_standard.csv changed:
uv run python .maui/scripts/with_secrets.py -- python scripts/generate_translation_macro.py
# if csv/metric_definitions.csv changed:
uv run python .maui/scripts/with_secrets.py -- python scripts/generate_metric_definitions_macro.py
# if a report config under models/reports/config/ changed:
uv run python scripts/list_tamanu_reports.py
```

---

## Cutting a release

Publishing a GitHub release for a `vX.Y.Z` tag, cut from the version branch, runs
`release-reporting-assets.yml`. It stamps the tag's version into `dbt_project.yml` and
`pyproject.toml` on the runner, builds the bundle, attaches it to the release and publishes it
to S3. Nothing is committed for a release: no version bump and no bundle. The branch's
`dbt_project.yml` must be on the same minor as the tag, or the build stops.

`compiled/` is untracked build output. See [README](README.md#creating-a-release).

## Tamanu minor-version upgrades

A MAUI card titled "Upgrade data models to latest available version v<major>.<minor>", a PR
whose title contains "Upgrade Tamanu version to <major>.<minor>" (the bot adds a conventional
commit prefix), or a `feature/tamanu-upgrade-v<major>.<minor>` branch is worked with the `tamanu-upgrade` skill (`maui-internal` plugin), not by hand. It does
not apply to a patch version.

---

## Codebase navigation

Reference locations for common pattern lookups — use these as starting points rather than
scanning the whole codebase:

| What you need | Where to look |
|---------------|---------------|
| Base model example | `models/bases/encounters.sql` + `models/bases/encounters.yml` |
| Dataset macro example | `macros/datasets/admissions.sql` |
| Report macro example | `macros/reports/admissions_line_list.sql` |
| Standard report example | `models/reports/sql/standard/admissions-line-list.sql` |
| Sensitive report example | `models/reports/sql/sensitive/sensitive-admissions-line-list.sql` |
| Report config example (standard) | `models/reports/config/standard/admissions-line-list.json` |
| Report config example (sensitive) | `models/reports/config/sensitive/sensitive-admissions-line-list.json` |
| Datetime macros | `macros/datetime.sql` |
| Translation macro | `macros/translations.sql` (hand-authored); `macros/default_translations.sql` is generated from the CSV — do not edit directly |
| Translation source | `csv/report_translations_standard.csv` |
| Metric definitions source | `csv/metric_definitions.csv` (generates `macros/metric_definitions.sql`; view at `models/metric_definitions.sql`) |
| Source doc blocks | `models/sources/<table>.md` |
| Deployment repo list | `.github/deployment-repos.yml` |

Release propagation: the deployment repos above pin a `tamanu-source-dbt`
version and are bumped **manually** per release — open one version-bump PR
against each (see the release conventions in maui-team). Forward-porting a
patch across higher-minor branches is a manual cherry-pick too; neither is
automated in this repo.

Quick search commands:

```bash
# Find all models referencing a base model
grep -r "ref('<model_name>')" models/
# e.g. grep -r "ref('encounters')" models/

# Find all models using a specific macro
grep -r "{{ <macro_name>" models/ macros/
# e.g. grep -r "{{ translate_label" models/ macros/

# Find reports not yet using a macro (e.g. locate old patterns to replace)
grep -r "<old_pattern>" models/reports/
# e.g. grep -r "at time zone" models/reports/
```

---

## Common multi-file workflows

For full step-by-step guides, see `.maui/knowledge/runbooks/`. Summary of when to use
parallel agents for each workflow:

**Adding a new report pair (standard + sensitive):**
Use the `build-tamanu-report` skill (`tamanu` plugin), which replaced the old `new-report`
runbook. Before writing any SQL, search
`models/reports/sql/standard/` for the closest existing report to use as a template.
Check translation coverage in parallel with finding the template.

**Rolling out a new macro to existing models:**
Follow `.maui/knowledge/runbooks/macro-change-impact.md`. Search for all affected files
before editing any of them — use parallel searches across model layers (bases, datasets,
reports) to build the complete list first.

**Creating a new base model:**
Check in parallel: (1) does a source definition already exist in `models/sources/`?
(2) does a doc block file exist in `models/sources/<table>.md`? (3) find a peer base
model in the same domain tag (`clinical`, `reference`, `log`, `administration`, `patient`)
to use as a reference. Only then create the new files.
