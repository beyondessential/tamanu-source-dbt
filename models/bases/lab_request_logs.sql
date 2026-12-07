{{ incremental_from_table(
    key='id',
    table='lab_request_logs',
    parents={
        'lab_requests': 'lab_request_id',
        'encounters': 'lab_requests.encounter_id'
    }
) }}
{{ lab_request_logs_base(network=none) }}
