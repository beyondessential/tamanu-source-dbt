{% docs appointments__start_time_iso %}
The appointment's scheduled start, exactly as Tamanu stores it: ISO-9075 text of the form
`YYYY-MM-DD HH24:MI:SS`, in the deployment's local time. `start_datetime` carries the same
instant as a timestamp and is what most callers want; this column exists for a date-range
filter that needs to compare against the stored value rather than a converted one.
{% enddocs %}
