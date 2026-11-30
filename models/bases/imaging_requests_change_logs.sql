{{ incremental_from_logs(
    key='imaging_request_id',
    table='imaging_requests'
) }}
{{ imaging_requests_change_logs_base(network=none) }}
