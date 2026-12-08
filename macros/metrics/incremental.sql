-- diff+merge: the incremental strategy for metric models on analytics targets (set in
-- dbt_project.yml). The model's query still computes every row, and this writes only the
-- difference into the existing table: rows no longer produced are deleted, rows not yet there
-- are inserted, and a changed row is one of each. The table is never dropped or renamed, so a
-- reader is never locked out and always sees one whole version of it; the delete and the
-- insert commit together.
--
-- Rows are compared whole, through a hash of every column, so the result is exactly what a
-- full rebuild produces and no unique key is needed. A hash is "changed" when the table and
-- the query hold a different number of rows with it, which also covers identical rows: three
-- copies in the table against two from the query replaces all of them.
{% macro get_incremental_diff_merge_sql(arg_dict) -%}
    {%- set target_relation = arg_dict['target_relation'] -%}
    {%- set temp_relation = arg_dict['temp_relation'] -%}
    {%- set names = arg_dict['dest_columns'] | map(attribute='name') | list -%}
    {%- set columns = get_quoted_csv(names) -%}
    {%- set quoted = [] -%}
    {%- for name in names -%}
        {%- do quoted.append('r.' ~ adapter.quote(name)) -%}
    {%- endfor -%}
    {#- uuid, not text: half the memory for the same 128 bits -#}
    {%- set row_hash = 'md5(row(' ~ quoted | join(', ') ~ ')::text)::uuid' -%}
    {#- A prefix, not a suffix: Postgres cuts a name at 63 characters, and dbt's temporary
        name already fills them for a long model name, so a suffix would be cut off and the
        two tables would share a name. -#}
    {%- set changed = adapter.quote('changed__' ~ temp_relation.identifier) %}

    create temporary table {{ changed }} on commit drop as
    with old_rows as (
        select {{ row_hash }} as row_hash, count(*) as copies
        from {{ target_relation }} r
        group by 1
    ),

    new_rows as (
        select {{ row_hash }} as row_hash, count(*) as copies
        from {{ temp_relation }} r
        group by 1
    )

    select coalesce(old_rows.row_hash, new_rows.row_hash) as row_hash
    from old_rows
    full join new_rows on new_rows.row_hash = old_rows.row_hash
    where old_rows.copies is distinct from new_rows.copies;

    analyze {{ changed }};

    delete from {{ target_relation }} r
    where {{ row_hash }} in (select row_hash from {{ changed }});

    insert into {{ target_relation }} ({{ columns }})
    select {{ columns }}
    from {{ temp_relation }} r
    where {{ row_hash }} in (select row_hash from {{ changed }})
{%- endmacro %}
