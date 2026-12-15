{%- set network = none -%}
-- int__vaccine_status_changes -- one row per change of a vaccination record's status: who made it,
-- when, the status it left and the status it entered, for every vaccination record of one partition.
--
-- The logic is in vaccine_status_changes_core(), which the Vaccine audit line list also calls with a
-- filter on the vaccinations it covers.
--
-- See specs/reports/vaccine-audit-line-list.md for the BL clauses this model implements.

{{ vaccine_status_changes_core(network=network) }}
