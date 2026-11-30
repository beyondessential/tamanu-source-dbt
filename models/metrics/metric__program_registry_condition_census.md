{% docs metric__program_registry_condition_census %}
D5 metric view for the program registry condition census indicator registered in
documentations/metrics/*.yml: program_registry_condition_census. One row per registry condition per
complete month in which the condition was held at the month end by a patient on the registry at
that month end.

A registry's condition list is its own -- ARF and RHD with a severity, type 1 and type 2 diabetes
and hypertension, acute and chronic hepatitis B -- so it is emitted as a disaggregation
(`condition_code`) rather than pivoted into a column per condition. A patient holding two
conditions contributes two rows in a month: count distinct `episode_id` for patients, sum
`value_numeric` for condition counts.

The population is `metric__program_registry_census`'s -- on the registry at the month end -- so
the two cannot disagree about who was on it. A condition counts from its recorded date until it is
deleted, or until its category becomes disproven, resolved or recorded in error. The category is
read as at the month end from the condition's change log where one exists (`category_basis`).
{% enddocs %}

{% docs metric__program_registry_condition_census__subject_id %}
The registration condition id: one condition record on one enrolment.
{% enddocs %}

{% docs metric__program_registry_condition_census__episode_id %}
The enrolment the condition is held on (`clinical__episode.episode_id`). Count it distinct for
patients.
{% enddocs %}

{% docs metric__program_registry_condition_census__condition_code %}
Code of the condition from the registry's own condition list.
{% enddocs %}

{% docs metric__program_registry_condition_census__condition %}
Name of the condition.
{% enddocs %}

{% docs metric__program_registry_condition_census__condition_category_code %}
The condition's category as at the month end -- `unknown` or a category the registry adds
(confirmed, suspected). NULL where none is set.
{% enddocs %}

{% docs metric__program_registry_condition_census__category_basis %}
How the category was read: `change log`, `carried back` (the earliest logged category, for a month
before the first logged change) or `current state` (no logged change at all).
{% enddocs %}
