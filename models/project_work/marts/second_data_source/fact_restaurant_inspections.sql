-- Fact table for DOHMH restaurant inspection violations

WITH stg_restaurant AS (
    SELECT * FROM {{ ref('stg_nyc_restaurant_inspections') }}
),

prepared AS (

    SELECT
        restaurant_id,
        inspection_date,
        violation_code,
        -- same NULL handling as the dimensions, so the keys match
        COALESCE(violation_code, 'NONE') AS violation_code_or_none,
        COALESCE(grade, 'NONE') AS grade_code,
        COALESCE(inspection_action, 'NONE') AS action_description,
        COALESCE(inspection_type, 'NONE') AS inspection_type,
        zip,
        borough,
        inspection_score,
        is_critical
    FROM stg_restaurant
    WHERE restaurant_id IS NOT NULL
      AND inspection_date IS NOT NULL

),

keyed AS (

    SELECT
        -- grain key: one row per restaurant, date, and violation
        {{ dbt_utils.generate_surrogate_key(['restaurant_id', 'inspection_date', 'violation_code_or_none']) }} AS inspection_violation_key,

        -- inspection key: one value per restaurant visit, for COUNT(DISTINCT)
        {{ dbt_utils.generate_surrogate_key(['restaurant_id', 'inspection_date']) }} AS inspection_key,

        -- date key (YYYYMMDD integer, matching dim_date)
        CAST(FORMAT_DATE('%Y%m%d', CAST(inspection_date AS DATE)) AS INT64) AS inspection_date_key,

        -- same location key as dim_location
        CASE
            WHEN zip IS NULL AND borough IS NULL THEN '-1'
            ELSE {{ dbt_utils.generate_surrogate_key(['borough', 'zip']) }}
        END AS location_key,

        -- same key as dim_name
        {{ dbt_utils.generate_surrogate_key(['restaurant_id']) }} AS restaurant_key,

        -- same key as dim_violation
        CASE
            WHEN violation_code IS NULL THEN '-1'
            ELSE {{ dbt_utils.generate_surrogate_key(['violation_code']) }}
        END AS violation_key,

        -- same key as dim_outcome
        {{ dbt_utils.generate_surrogate_key(['grade_code', 'action_description', 'inspection_type']) }} AS outcome_key,

        -- measures; degenerate 
        is_critical,
        inspection_score

    FROM prepared

)

SELECT * FROM keyed