{#- Body of `discharges` and of its copy for each sensitive network. See
    specs/dbt-model/sensitive-facility-partition.md for the BL clauses. -#}
{%- macro discharges_base(network=none) -%}
{#- One row per encounter: the earliest discharge recorded against it.

    Deduped with `not exists` rather than `distinct on (d.encounter_id)`. DISTINCT ON is a
    pushdown barrier, so a caller filtering by encounter_id had to build and sort this whole
    table first; a plain `where` lets that filter reach the index on discharges.

    `(created_at, id)` rather than created_at alone, so a tie resolves to the same row every
    run.

    Incremental on encounter_id: a change to any of an encounter's discharges (a deletion, an
    earlier one syncing late) re-picks the encounter's first discharge. -#}
select
    d.id,
    d.note,
    d.encounter_id,
    d.discharger_id as discharged_by_id,
    d.disposition_id,
    greatest(d.updated_at_sync_tick, e.updated_at_sync_tick) as updated_at_sync_tick
from {{ source('tamanu', 'discharges') }} d
join {{ source('tamanu', 'encounters') }} e on e.id = d.encounter_id
where d.deleted_at is null
    and e.deleted_at is null
    and e.patient_id != '{{ var("test_patient") }}'
    and not exists (
        select 1
        from {{ source('tamanu', 'discharges') }} d2
        where d2.encounter_id = d.encounter_id
            and d2.deleted_at is null
            and (d2.created_at, d2.id) < (d.created_at, d.id)
    )
    -- BL-005: the row follows its encounter's partition
    and {{ location_id_in_partition('e.location_id', network) }}
{%- if is_incremental() %}
    and d.encounter_id in (
        select d3.encounter_id
        from {{ source('tamanu', 'discharges') }} d3
        where d3.updated_at_sync_tick >= {{ last_sync_tick() }}
        union
        select e2.id
        from {{ source('tamanu', 'encounters') }} e2
        where e2.updated_at_sync_tick >= {{ last_sync_tick() }}
    )
    {%- endif %}
{%- endmacro %}
