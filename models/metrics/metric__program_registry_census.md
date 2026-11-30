{% docs metric__program_registry_census %}
D5 metric view for the program registry census indicator registered in
documentations/metrics/*.yml: program_registry_census. One row per enrolment per complete month in
which the enrolment was active at the month end -- point-in-time grain, so summing
`value_numeric` within one `registry_code` and month is the caseload at that month end.

Where `metric__program_registry_enrolment` answers *who enrolled and when did they leave*, this
answers *who was on the registry at the end of each month, and in which clinical status*. Status is
read as at the month end from the registration's change history, not from the registration as it
stands now, so a patient who moved from "Urgent follow up" to "Routine follow up" in June counts in
the first in May and the second in July.

**Caseload** at a month end: `sum(value_numeric)` for that `period_start`. **Status mix over time**:
group by `period_start` and `clinical_status_code`. **New enrolments**: filter
`is_new_enrolment`. **A registry's own status list is a group-by, not a column**, exactly as in the
enrolment metric.

**History coverage.** Tamanu logs registration changes from 2.33.0. An enrolment created before
then and first changed after it has no recorded state for its early months, so its earliest
recorded state is carried back (`state_basis = 'carried back'`). An enrolment removed before 2.33.0
with nothing logged since has no record of ever having been active and is not counted in any month.
`state_basis` sizes both effects.

**Where the patient is followed.** Tamanu keeps only the current `currently_at_id`, so every month
carries where the patient is followed now. `facility_id`, the registering facility, does not change.
{% enddocs %}

{% docs metric__program_registry_census__period_start %}
First day of the month whose end the state is read at.
{% enddocs %}

{% docs metric__program_registry_census__period_end %}
Last day of that month. The state is as at the end of this day.
{% enddocs %}

{% docs metric__program_registry_census__value_numeric %}
Always 1: one enrolment active at the month end. Additive, so a sum is a caseload at any grain
within one month. Summing across months counts patient-months, not patients.
{% enddocs %}

{% docs metric__program_registry_census__clinical_status_code %}
Code of the clinical status the enrolment held at the month end, from the registry's own status
list. NULL where no status was set.
{% enddocs %}

{% docs metric__program_registry_census__clinical_status %}
Name of the clinical status held at the month end.
{% enddocs %}

{% docs metric__program_registry_census__state_basis %}
How the month-end state was read: `change log` (a logged change at or before the month end),
`current state` (the registration as it stands now, where nothing later was logged) or
`carried back` (the earliest recorded state, for a month before the first logged change).
{% enddocs %}

{% docs metric__program_registry_census__is_new_enrolment %}
True in the month the enrolment began.
{% enddocs %}

{% docs metric__program_registry_census__months_since_enrolment %}
Whole calendar months from the enrolment month to this month; 0 in the enrolment month.
{% enddocs %}
