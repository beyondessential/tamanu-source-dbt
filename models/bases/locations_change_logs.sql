{{ incremental_from_logs(
    key='location_id',
    table='locations'
) }}
{{ locations_change_logs_base(network=none) }}
