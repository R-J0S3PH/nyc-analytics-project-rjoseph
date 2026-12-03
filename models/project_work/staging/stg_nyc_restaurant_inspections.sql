-- Clean and standardize DOHMH restaurant inspection data
-- One row per violation cited during one inspection of one restaurant
-- Inspections with no violations stay as one row with a NULL violation_code

WITH source AS (
    SELECT * FROM {{ source('raw', 'source_restaurant_inspections') }}
),

cleaned AS (
    SELECT
        -- Identifiers and names
        -- renamed camis and dba to clearer names
        CAST(camis AS STRING) AS restaurant_id,
        CAST(dba AS STRING) AS restaurant_name,
        CAST(cuisine_description AS STRING) AS cuisine_description,

        -- Dates
        CAST(inspection_date AS TIMESTAMP) AS inspection_date,
        CAST(grade_date AS TIMESTAMP) AS grade_date,
        CAST(record_date AS TIMESTAMP) AS record_date,

        -- Inspection details
        CAST(inspection_type AS STRING) AS inspection_type,
        UPPER(TRIM(CAST(action AS STRING))) AS inspection_action,
        -- score is cast to integer (must NOT be summed across rows)
        CAST(score AS INT64) AS inspection_score,
        -- keep only valid grade letters; blanks or other values become NULL
        CASE
            WHEN UPPER(TRIM(grade)) IN ('A', 'B', 'C', 'P', 'Z', 'N') THEN UPPER(TRIM(grade))
            ELSE NULL
        END AS grade,

        -- Violation details
        UPPER(TRIM(CAST(violation_code AS STRING))) AS violation_code,
        CAST(violation_description AS STRING) AS violation_description,
        UPPER(TRIM(CAST(critical_flag AS STRING))) AS critical_flag,
        CASE
            WHEN UPPER(TRIM(critical_flag)) = 'CRITICAL' THEN TRUE --simplifies which rows are critical
            ELSE FALSE
        END AS is_critical,

        -- Location: zip cleaning copied from the 311 staging model
        CASE
            WHEN UPPER(TRIM(CAST(zipcode AS STRING))) IN ('N/A', 'NA') THEN NULL
            WHEN UPPER(TRIM(CAST(zipcode AS STRING))) = 'ANONYMOUS' THEN 'Anonymous'
            WHEN LENGTH(CAST(zipcode AS STRING)) = 5 THEN CAST(zipcode AS STRING)
            WHEN LENGTH(CAST(zipcode AS STRING)) = 9 THEN CAST(zipcode AS STRING)
            WHEN LENGTH(CAST(zipcode AS STRING)) = 10
                AND REGEXP_CONTAINS(CAST(zipcode AS STRING), r'^\d{5}-\d{4}')
            THEN CAST(zipcode AS STRING)
            ELSE NULL
        END AS zip,

        -- Location: standardized borough, renamed from boro so it matches the 311 column name
        -- 'Missing' in the source maps to UNKNOWN, so the row is kept but labeled
        CASE
            WHEN UPPER(TRIM(boro)) = 'MANHATTAN' THEN 'Manhattan'
            WHEN UPPER(TRIM(boro)) = 'BRONX' THEN 'Bronx'
            WHEN UPPER(TRIM(boro)) = 'BROOKLYN' THEN 'Brooklyn'
            WHEN UPPER(TRIM(boro)) = 'QUEENS' THEN 'Queens'
            WHEN UPPER(TRIM(boro)) = 'STATEN ISLAND' THEN 'Staten Island'
            ELSE 'UNKNOWN or CITYWIDE'
        END AS borough,

        CAST(street AS STRING) AS street_name,
        CAST(latitude AS DECIMAL) AS latitude,
        CAST(longitude AS DECIMAL) AS longitude,
        
        -- Metadata
        CURRENT_TIMESTAMP() AS _stg_loaded_at

    FROM source

    -- Filters
    -- drops rows missing the restaurant ID or inspection date, since they can't be used
    WHERE camis IS NOT NULL
      AND inspection_date IS NOT NULL
    -- keep the same window as the 311 data; this also excludes the 01/01/1900 placeholder dates
    AND CAST(inspection_date AS DATE) >= DATE '2020-01-01'

    -- Deduplicate
    QUALIFY ROW_NUMBER() OVER ( --
        PARTITION BY camis, inspection_date, violation_code -- groups resturants, inspection date, and violation
        ORDER BY record_date DESC -- orders from newest to oldest
    ) = 1 -- keeps newest row version and remove dulicates
)

SELECT * FROM cleaned
-- All should be part of this table after running: stg_nyc_restaurant_inspections