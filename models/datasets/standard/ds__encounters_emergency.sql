-- Env-aware materialisation: a table on analytics targets, a view everywhere else.
{{ config(
    materialized=('table' if target.name.startswith('analytics') else 'view'),
) }}

{{ encounters_emergency_dataset(network=none) }}
