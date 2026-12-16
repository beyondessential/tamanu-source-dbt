{%- macro _get_current(datetime_type, native_function) -%}
    {%- set var_name = 'test_current_' ~ datetime_type -%}
    {%- if var(var_name, none) -%}
        '{{ var(var_name) }}'::{{ datetime_type }}
    {%- else -%}
        {{ native_function }}
    {%- endif -%}
{%- endmacro -%}

{%- macro get_current_date() -%}
    {{ _get_current('date', 'current_date') }}
{%- endmacro -%}

{%- macro get_current_timestamp() -%}
    {{ _get_current('timestamp', 'now()') }}
{%- endmacro -%}

{%- macro to_user_selected_timezone(field) -%}
{# Interprets the stored naive timestamp as the central TZ, then converts to the
   user-selected TZ. When :timezone is empty this is a no-op by design — the
   round-trip normalises the output to a naive timestamp for to_char. #}
{%- if flags.WHICH == 'compile' -%}
(({{ field }} at time zone '{{ var("timezone") }}') at time zone coalesce(nullif(:timezone, ''), '{{ var("timezone") }}'))
{%- else -%}
{{ field }}
{%- endif -%}
{%- endmacro -%}

{%- macro in_user_selected_date_range(field, from_bound, to_bound) -%}
{# True when the field, in the viewer's timezone, falls within [from_bound, to_bound], and
   false otherwise, including when the field is null. Written as a case expression so the
   planner estimates it at half the rows it is applied to. The same range written as two
   comparisons on to_user_selected_timezone() has no statistics behind it, so the planner
   keeps a fixed 0.5% of the rows, and every join above the filter is planned for a handful
   of rows. Pair it with a candidate bound on the stored column, which is what the estimate
   then rests on. #}
case
    when {{ to_user_selected_timezone(field) }} >= {{ from_bound }}
        and {{ to_user_selected_timezone(field) }} <= {{ to_bound }}
        then true
    else false
end
{%- endmacro -%}
