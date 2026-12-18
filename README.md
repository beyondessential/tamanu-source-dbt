# Tamanu standard models

A dbt project of Tamanu's standard models. This includes:

- raw (or source) schema
- reporting schema
- analytics schema (upcoming)

## AI Rules

This project includes AI rules for AI assistants located in the `ai/` directory.

To use these AI rules with Cline or Cursor, you need to create a symbolic link to the `ai/` directory to make the rules accessible to your AI assistant.

## Local development

Python and dbt dependencies are managed with [uv](https://docs.astral.sh/uv/) from
`pyproject.toml`. Database credentials aren't kept on disk: run project commands through the
secrets runner, which loads them when the command runs and passes them only to that command:

```bash
uv run python .maui/scripts/with_secrets.py --check                  # what resolves, and from where (names only)
uv run python .maui/scripts/with_secrets.py -- dbt deps              # one-time: install dbt packages
uv run python .maui/scripts/with_secrets.py -- dbt build             # build + test
uv run python .maui/scripts/with_secrets.py -- sqlfluff lint models
```

[`secret-sources.ini`](secret-sources.ini) says where each value comes from:

- **Release database** (`TAMANU_RL_*`, the `reporting_release` and `analytics` targets): the
  release server on the `main` Kubernetes cluster for the version being worked on. The series
  comes from `version:` in `dbt_project.yml`:
  `tamanu-release-2-66` on `main`, `tamanu-release-2-64` on `2.64`. To build against another
  version deliberately, set `MAUI_RELEASE_SERIES=2.64` for the run.
- **Demo database** (`TAMANU_DEMO_*`): the generic `tamanu-playground-demo` server on the `demo`
  Kubernetes cluster, database name included — no Bitwarden needed for either target.
- **`DBT_PROFILES_DIR=config`**, so dbt finds `config/profiles.yml` without a `--profiles-dir` flag.

One-time setup (kubectl contexts) is in
`.maui/knowledge/standards/secrets-conventions.md`. Run `dbt deps` once before building or
linting. There is no session-start hook or manual `venv` activation — the runner puts `.venv`
first on `PATH`. A `.env` used with `uv run --env-file .env <cmd>` still works while you migrate.

## SQL linting

We use SQLFluff and the configuration file is located in the root folder and is named `.sqlfluff`.

There are two commands available to run:

- `sqlfluff lint models` - Lints the file (does not apply fix)
- `sqlfluff fix models` - Fixes the SQL files

## Upgrading Tamanu Version

**Automated Upgrade (Recommended):** Use the GitHub Actions workflow to automatically upgrade to the latest Tamanu version or specify a version manually.

Quick start:
1. Go to Actions → "Tamanu Version Upgrade"
2. Click "Run workflow"
3. Leave version empty for auto-detection or specify a version
4. Review and merge the generated PR
5. After merging, run locally: `python scripts/build_reporting_assets.py`

The GitHub Actions workflow updates the version and refreshes source models. After merging, you need to run the build script locally to prepare models and generate reporting assets (requires database connection).

## Refresh Tamanu source models
To refresh the source models from the Tamanu repository, execute the following command:
`python scripts/refresh_tamanu_source.py`

This command pulls the source model information from the Tamanu repository based on the version specified in the dbt_project.yml file. All models located under the `tamanu/database/model/central-server/public/` folder (remote tamanu repository) will be copied to the `models/sources/` folder (local repository).

## Build Reporting Assets

After upgrading the Tamanu version (via GitHub Actions), build the reporting assets:

```bash
python scripts/build_reporting_assets.py
```

This script performs the following steps:
1. Generate survey models (for non-standard deployments)
2. Validate report configurations
3. Process translations (check, generate macro, convert to Excel)
4. Clean and prepare dbt environment
5. Build dbt models and documentation
6. Generate language-specific reports for all supported languages
7. List all Tamanu reports

The generated assets are written to the `compiled/` folder, which is not committed. The published bundle is built in CI when a release is published. The documentation is versioned and placed in a subfolder:
- Dataset SQL scripts: `compiled/views/reporting_schema_build_script.sql`
- Compiled report JSON files: `compiled/reports/`
- Import script: `compiled/reports/importReports.js`
- Versioned documentation: `compiled/v{VERSION}/reporting-docs-v{VERSION}-{DEPLOYMENT}.html`

## Sensitive Network Reporting

A deployment with sensitive facilities lists its sensitive networks, by `sensitive_networks.code`,
in the `sensitive_networks` var of its `dbt_project.yml`, then generates each network's models,
property files and report configs into its own repo and commits them:

```bash
python dbt_packages/tamanu_source_dbt/scripts/generate_sensitive_network_models.py
```

Each network gets its own copy of every partitioned dataset and report, named
`ds__sn_<network>_<name>` and `sensitive-<network>-<name>`, holding only that network's
facilities. A facility in a network the var does not list appears in no model. The generated
models are tagged `restricted`: they are included when generating reports and the reporting
schema script only while the var lists a network, and are otherwise left out of both
`generate_project_reports()` and `generate_reporting_schema_script()`.

The var is read at script run-time from `dbt_project.yml` via `get_dbt_project_vars()`, not
from the dbt runtime context, so it must be set in the file before running the build scripts.
The rules are in `specs/dbt-model/sensitive-facility-partition.md`.

## Generate survey models
To automatically generate dbt models and documentation for surveys from database, execute the following command:
```
python scripts/generate_survey_models.py
```
This will generate models and documentation for all surveys in the Tamanu database.

## Generate report boilerplate
Execute the following command to generate boilerplate SQL and JSON files:
```bash
python scripts/report_generator.py [OPTIONS]
```
### Command-Line Arguments
- `--project` / `-p`: Project name (defaults to "generic")
- `--name` / `-n`: Report name (defaults to timestamped name like "report-20241205_143022")

## Script to list Tamanu reports

This script generates a list of all reports in the repository and outputs the result in a Markdown file.

### Usage
To generate a report list:

```
python scripts/list_tamanu_reports.py
```

Commit the regenerated `list_tamanu_reports.md` with any change to a report config. CI fails
when the committed list differs from what the script produces.

## Importing reports to a deployment

To import the compiled report definitions (and optionally a reporting schema) into a
central server running on Kubernetes, use the scripts in
[scripts/import-reports/](scripts/import-reports/). There is a PowerShell version for
Windows (`import-reports-k8s.ps1`) and an equivalent Bash version for macOS/Linux
(`import-reports-k8s.sh`). They switch the kubectl context first and **default to the
demo cluster** (configurable via `--context` / `-Context`). Each run prints a read-only
plan and only writes once you type the namespace to confirm. Pass a compiled bundle
folder with `-Bundle` / `--bundle` to import its reports and schema together. See
[scripts/import-reports/README.md](scripts/import-reports/README.md) for prerequisites,
options, and examples.

## Versioning

We will use semantic versioning `< major >`.`< minor >`.`< patch >`. This number will mirror Tamanu's release
`< major >`.`< minor >` version numbers with the `< patch >` number for patching within this repository.

## Creating a release

A release is a GitHub release for a `vX.Y.Z` tag. CI sets the version and builds the bundle,
so nothing is committed for it: no version bump and no bundle.

Releases are usually cut from the maintenance branch for the version (`2.60`, `2.59`, …),
not from `main`. `main` carries the next in-development version.

1. Merge the changes to be released into the version branch.
2. Draft a GitHub release: choose the version branch, tag it `vX.Y.Z`, and publish.

Publishing the release triggers `release-reporting-assets.yml`, which stamps the tag's
version into `dbt_project.yml` and `pyproject.toml` on the runner, builds the bundle for the
release tag, attaches it to the release, uploads it to S3 and registers it with the
meta-server. The branch's `dbt_project.yml` must be on the same minor as the tag, or the
build stops. Never upload bundles by hand. If a release publishes nothing, check the
Release Reporting Assets run for the tag. It can be started again by hand with the tag. The
workflow file that runs is the one at the release tag, so a change to it reaches a release
only when it is on the branch before the tag is cut.

`tamanu-dbt-*` repos publish through `publish-artifacts.yml` and are unchanged.

## Licence

Copyright (C) 2026 BES International Limited.

This project is licensed under the GNU General Public License, Version 3.0
([LICENSE](LICENSE)) or <https://www.gnu.org/licenses/gpl-3.0-standalone.html>, or any
later version of that licence, at your option.

`models/sources/` and `models/logs/` are not authored here. They are copied verbatim from
`database/model/public` and `database/model/logs` in
[beyondessential/tamanu](https://github.com/beyondessential/tamanu) by
`scripts/refresh_tamanu_source.py`, and re-synced on every Tamanu upgrade. Those files fall
under Tamanu's default GPL 3.0-or-later terms. Edit them upstream, not here.
