-- Restaurant name dimension for DOHMH inspections
WITH stg_restaurant AS (
    SELECT * FROM {{ ref('stg_nyc_restaurant_inspections') }}
),

distinct_restaurant AS (

    SELECT
        restaurant_id,
        CASE
            WHEN restaurant_name IS NULL OR TRIM(restaurant_name) = '' THEN 'UNKNOWN'
            ELSE restaurant_name
        END AS restaurant_name,
        cuisine_description
    FROM stg_restaurant
    WHERE restaurant_id IS NOT NULL
    -- most current name for location
    QUALIFY ROW_NUMBER() OVER ( -- depulicate, copied from staging sql
        PARTITION BY restaurant_id
        ORDER BY inspection_date DESC
    ) = 1

),

restaurant_dimension AS (

    SELECT
        {{ dbt_utils.generate_surrogate_key(['restaurant_id']) }} AS restaurant_key,
        restaurant_id,
        restaurant_name,
        cuisine_description
    FROM distinct_restaurant

),

null_placeholder AS (

    SELECT
        '-1' AS restaurant_key,
        CAST(NULL AS STRING) AS restaurant_id,
        'UNKNOWN' AS restaurant_name,
        CAST(NULL AS STRING) AS cuisine_description

)

SELECT * FROM restaurant_dimension
UNION ALL
SELECT * FROM null_placeholder