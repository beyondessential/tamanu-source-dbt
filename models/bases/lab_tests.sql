{{ incremental_from_table(
    key='id',
    table='lab_tests',
    parents={
        'lab_requests': 'lab_request_id',
        'encounters': 'lab_requests.encounter_id'
    }
) }}
{{ lab_tests_base(network=none) }}
