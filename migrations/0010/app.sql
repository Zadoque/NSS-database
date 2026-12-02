-- The clinical publisher reads only validated notifications from the
-- operational database; it writes aggregates through the analytics role.
GRANT USAGE ON SCHEMA veterinary TO :"analytics_reader";
GRANT SELECT (source_record_id, disease_code, species_code, sex_code,
              castration_code, age_band_code, breed_name, is_mixed_breed,
              notification_date, territory_basis, municipality_ibge, neighborhood_id)
ON veterinary.v_ingestion_eligible TO :"analytics_reader";
