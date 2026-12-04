-- metric__billing -- D5 metric view for the patient billing indicators registered in
-- documentations/metrics/billing.yml: invoice, invoice_total, invoice_item_adjustment,
-- invoice_insurance_coverage, invoice_discount, invoice_patient_total, invoice_patient_paid,
-- invoice_patient_balance, invoice_patient_payment and invoice_seen_by_billing.
-- See specs/dbt-model/metric__billing.md for the BL clauses this model implements
-- (BL-001..BL-021).
--
-- Per-subject grain. The eight invoice metrics have one row per non-cancelled invoice, dated
-- to the invoice. invoice_patient_payment has one row per patient payment or refund, dated to
-- the payment. Every row of an invoice carries the same disaggregations, so a consumer can
-- group invoice and payment rows together.
--
-- BL-001: the registry carries the definitions, and this model is their implementation.

with invoices as (
    select * from {{ ref('ds__encounter_invoices') }}
    -- BL-002: in-progress and finalised invoices only
    where status in ('in_progress', 'finalised')
),

visit_occurrence as (
    select * from {{ ref('clinical__visit_occurrence') }}
),

locations as (
    select * from {{ ref('locations') }}
),

-- BL-020: invoices billing staff have acted on, other than by finalising them
billing_activity as (
    select invoice_id::varchar as invoice_id from {{ ref('invoice_items') }}
    where approved
    union
    -- BL-021: any patient payment, refunded or not, and never an insurer payment
    select invoice_id::varchar from ({{ invoice_payment_amounts('patient') }}) pay
    union
    select invoice_id::varchar from {{ ref('invoices_invoice_insurance_plans') }}
    union
    select invoice_id::varchar from {{ ref('invoice_discounts') }}
),

invoice_context as (
    select
        i.invoice_id::varchar as invoice_id,
        i.status as invoice_status,
        -- BL-003: invoice date and time, already deployment-local
        i.invoice_datetime,
        -- BL-004: the dataset's resolved figures, unchanged, with NULL emitted as 0
        -- BL-017: the invoice's current figures, so a later change restates its month
        coalesce(i.invoice_total, 0) as invoice_total,
        coalesce(i.item_adjustment, 0) as item_adjustment,
        coalesce(i.insurance_coverage, 0) as insurance_coverage,
        coalesce(i.invoice_discount, 0) as invoice_discount,
        coalesce(i.patient_subtotal, 0) as patient_total,
        coalesce(i.patient_payment, 0) as patient_paid,
        -- BL-020: finalised, or any other billing activity on the invoice
        (
            i.status = 'finalised'
            or ba.invoice_id is not null
        ) as is_seen_by_billing,
        -- BL-012: the facility of the encounter's location
        l.facility_id,
        -- BL-019: the encounter's OMOP Visit concept and its name, as
        -- clinical__visit_occurrence carries them
        vo.visit_concept_id,
        vo.visit_concept_name,
        -- BL-011: current values, unresolved and ungrouped
        vo.department_id,
        vo.visit_source_value as encounter_type
    from invoices i
    join visit_occurrence vo
        on vo.visit_occurrence_id = i.encounter_id
    join locations l
        on l.id = vo.care_site_id
    -- BL-020: joined once. billing_activity has one row per invoice
    left join billing_activity ba
        on ba.invoice_id = i.invoice_id::varchar
),

invoice_rows as (
    select
        m.metric_id,
        ic.invoice_id as subject_id,
        ic.invoice_datetime as period_start,
        -- BL-003: invoice rows at minute granularity
        'minute'::text as period_granularity,
        m.value_numeric,
        ic.invoice_id,
        ic.invoice_status,
        ic.facility_id,
        ic.visit_concept_id,
        ic.visit_concept_name,
        ic.department_id,
        ic.encounter_type
    from invoice_context ic
    cross join lateral (
        values
        -- BL-006: the invoice count, 1 per invoice
            ('invoice', 1::numeric),
            -- BL-004: the invoice amounts
            ('invoice_total', ic.invoice_total),
            ('invoice_item_adjustment', ic.item_adjustment),
            ('invoice_insurance_coverage', ic.insurance_coverage),
            ('invoice_discount', ic.invoice_discount),
            ('invoice_patient_total', ic.patient_total),
            ('invoice_patient_paid', ic.patient_paid),
            -- BL-005: negative when the invoice is overpaid
            ('invoice_patient_balance', ic.patient_total - ic.patient_paid),
            -- BL-020: 1 when seen by billing, so a sum counts the invoices seen
            ('invoice_seen_by_billing', case when ic.is_seen_by_billing then 1 else 0 end::numeric)
    ) m (metric_id, value_numeric)
),

payment_rows as (
    select
        'invoice_patient_payment'::text as metric_id,
        pay.payment_id::varchar as subject_id,
        -- BL-007: dated to the payment
        pay.payment_date::timestamp as period_start,
        'day'::text as period_granularity,
        -- BL-007: a refund is negated, so it nets against the payment it reverses
        -- BL-008: so an invoice's payment rows sum to its invoice_patient_paid
        pay.signed_amount::numeric as value_numeric,
        -- BL-013: the invoice's disaggregations, and the inner join drops payments on
        -- cancelled invoices (BL-002)
        ic.invoice_id,
        ic.invoice_status,
        ic.facility_id,
        ic.visit_concept_id,
        ic.visit_concept_name,
        ic.department_id,
        ic.encounter_type
    -- BL-007: patient payments only, from the shared invoice_payment_amounts() macro
    from ({{ invoice_payment_amounts('patient') }}) pay
    join invoice_context ic
        on ic.invoice_id = pay.invoice_id::varchar
),

billing_rows as (
    select * from invoice_rows
    union all
    select * from payment_rows
)

-- BL-014: counts and amounts only, and the consumer forms rates and running totals
-- BL-016: no patient identifier or patient attribute is selected
select
    metric_id::text as metric_id,
    null::text as variant_id,
    subject_id,
    period_start,
    null::timestamp as period_end,
    period_granularity,
    value_numeric,
    null::boolean as value_boolean,
    invoice_id,
    invoice_status::text as invoice_status,
    facility_id,
    visit_concept_id,
    visit_concept_name,
    department_id,
    encounter_type::text as encounter_type
from billing_rows
