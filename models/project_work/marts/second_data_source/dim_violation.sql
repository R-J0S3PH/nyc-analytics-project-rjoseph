-- Violation dimension for restaurant inspections
-- Grain: one row per distinct violation_code

WITH stg_restaurant AS (
    SELECT * FROM {{ ref('stg_nyc_restaurant_inspections') }}
),

distinct_violations AS (

    SELECT
        violation_code,
        violation_description,
        critical_flag
    FROM stg_restaurant
    WHERE violation_code IS NOT NULL
    -- keeps one description per code, in case the source has more than one
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY violation_code
        ORDER BY violation_description
    ) = 1

),

violation_dimension AS (

    SELECT
        {{ dbt_utils.generate_surrogate_key(['violation_code']) }} AS violation_key,
        violation_code,
        violation_description,
        critical_flag
    FROM distinct_violations

),

-- placeholder for inspections that cited no violation
null_placeholder AS (

    SELECT
        '-1' AS violation_key,
        CAST(NULL AS STRING) AS violation_code,
        'No violation cited' AS violation_description,
        'Not Applicable' AS critical_flag

)

SELECT * FROM violation_dimension
UNION ALL
SELECT * FROM null_placeholder