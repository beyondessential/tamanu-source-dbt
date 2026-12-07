{{ incremental_from_table(
    key='id',
    table='imaging_results',
    parents={
        'imaging_requests': 'imaging_request_id',
        'encounters': 'imaging_requests.encounter_id'
    }
) }}
{{ imaging_results_base(network=none) }}
