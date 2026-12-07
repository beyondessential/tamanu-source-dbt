{{ incremental_from_table(
    key='id',
    table='imaging_request_areas',
    parents={
        'imaging_requests': 'imaging_request_id',
        'encounters': 'imaging_requests.encounter_id'
    }
) }}
{{ imaging_request_areas_base(network=none) }}
