-- Imaging type code -> the label the deployment shows for it in Tamanu.
-- See specs/dbt-model/map__imaging_type.md for the BL clauses this model implements.

with setting_labels as (
    select
        imaging_type,
        label
    from {{ ref('imaging_type_settings') }}
    -- BL-005: an empty or whitespace-only label counts as no label
    where nullif(trim(label), '') is not null
),

-- BL-004: a label for every value of Tamanu's IMAGING_TYPES
standard_labels as (
    select
        imaging_type,
        label
    from (
        values
            ('angiogram', 'Angiogram'),
            ('cArm', 'C-arm'),
            ('colonoscopy', 'Colonoscopy'),
            ('ctScan', 'CT Scan'),
            ('ecg', 'ECG'),
            ('echocardiogram', 'Echocardiogram'),
            ('endoscopy', 'Endoscopy'),
            ('fluroscopy', 'Fluroscopy'),
            ('holterMonitor', 'Holter Monitor'),
            ('mammogram', 'Mammogram'),
            ('mammogramDiag', 'Mammogram (diagnostic)'),
            ('mammogramScreen', 'Mammogram (screening)'),
            ('mri', 'MRI'),
            ('orthopantomography', 'Orthopantomography'),
            ('stressTest', 'Stress Test'),
            ('ultrasound', 'Ultrasound'),
            ('vascularStudy', 'Vascular Study'),
            ('xRay', 'X-Ray'),
            ('xRayPortable', 'X-ray (portable)')
    ) t (imaging_type, label)
)

select
    coalesce(s.imaging_type, d.imaging_type) as imaging_type,
    -- BL-003: the setting's label, as stored, wins over the standard one
    coalesce(s.label, d.label) as label,
    -- BL-006: where the label came from
    case when s.label is not null then 'setting' else 'standard' end as label_source
from setting_labels s
full join standard_labels d
    on d.imaging_type = s.imaging_type
