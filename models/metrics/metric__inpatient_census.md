{% docs metric__inpatient_census %}
D5 metric view for the daily ward census indicators registered in documentations/metrics/*.yml:
inpatient_census, inpatient_available_bed.

**inpatient_census** has one row per admitted patient per day, in the location they occupied at
the end of that day. A patient moved between wards is counted in the ward they left up to the day
before the move and in the ward they moved to from the day of the move, and an overnight stay is
not counted on its discharge day. A stay admitted and discharged on one date is counted once, on
that date, and flagged `is_same_day`.

**Patients in a ward on a day**: `sum(value_numeric)` for that `period_start` and
`location_group_name`. **Patient days** (occupied bed days) over a period: the same sum across its
days. Summing across days counts days, not patients.

**inpatient_available_bed** has one row per bed per day. A bed is a location that holds one
patient. Tamanu keeps the bed list as it stands now, so every day carries today's beds.

**Bed occupancy**: `sum(value_numeric)` over inpatient_census rows where `is_bed`, divided by
`sum(value_numeric)` over inpatient_available_bed rows, for the same ward and period.

Only complete days are emitted: the current day appears once it has ended.

See specs/dbt-model/metric__inpatient_census.md for the BL clauses.
{% enddocs %}
