{{ incremental_from_logs(
    key='lab_request_id',
    table='lab_requests'
) }}
{{ lab_requests_change_logs_base(network=none) }}
