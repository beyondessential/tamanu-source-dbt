{{ incremental_from_table(
    key='id',
    table='triages',
    parents={'encounters': 'encounter_id'}
) }}
{{ triages_base(network=none) }}
