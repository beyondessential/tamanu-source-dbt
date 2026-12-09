-- The deployment's imaging type labels from Tamanu's `imagingTypes` setting, one row per
-- labelled type. See specs/dbt-model/map__imaging_type.md for the BL clauses this model implements.
select
    split_part(key, '.', 2) as imaging_type,
    value #>> '{}' as label
from {{ source('tamanu', 'settings') }}
-- BL-001: only the imaging type label rows, so no other setting reaches the reporting schema
where
    key like 'imagingTypes.%.label'
    and split_part(key, '.', 3) = 'label'
    and jsonb_typeof(value) = 'string'
    -- BL-002: the global setting only, not soft-deleted
    and scope = 'global'
    and facility_id is null
    and deleted_at is null
