{{ incremental_from_table(
    key='id',
    table='lab_test_panel_requests',
    parents={'encounters': 'encounter_id'}
) }}
{{ lab_test_panel_requests_base(network=none) }}
