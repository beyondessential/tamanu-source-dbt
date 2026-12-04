-- Env-aware materialisation: a table on analytics targets, a view everywhere else.
{{ config(
    materialized=('table' if target.name.startswith('analytics') else 'view'),
) }}

{{ encounter_invoices_dataset(network=none) }}
