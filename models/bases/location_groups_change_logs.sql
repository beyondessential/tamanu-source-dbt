{{ incremental_from_logs(
    key='location_group_id',
    table='location_groups'
) }}
{{ location_groups_change_logs_base(network=none) }}
