-- Fact table: DOHMH restaurant inspection violations
-- Grain: one row per violation_code cited during one inspection of one restaurant.
-- An inspection with no violations has one row, with violation_key = '-1'.

WITH stg_restaurant AS (
    SELECT * FROM {{ ref('stg_nyc_restaurant_inspections') }}
    WHERE restaurant_id IS NOT NULL
      AND inspection_date IS NOT NULL
),

-- Dimensions, read once each
dim_date AS (
    SELECT date_key, full_date FROM {{ ref('dim_date') }}
),

dim_location AS (
    SELECT location_key, borough, zip FROM {{ ref('dim_location') }}
),

dim_restaurant AS (
    SELECT restaurant_key, restaurant_id FROM {{ ref('dim_name') }}
),

dim_violation AS (
    SELECT violation_key, violation_code FROM {{ ref('dim_violation') }}
),

dim_outcome AS (
    SELECT outcome_key, grade_code, action_description, inspection_type FROM {{ ref('dim_outcome') }}
),

-- Apply the same NULL-to-'NONE' rules as dim_outcome, so the join matches
prepared AS (
    SELECT
        restaurant_id,
        inspection_date,
        violation_code,
        COALESCE(grade, 'NONE') AS grade_code,
        COALESCE(inspection_action, 'NONE') AS action_description,
        COALESCE(inspection_type, 'NONE') AS inspection_type,
        borough,
        zip,
        inspection_score,
        is_critical
    FROM stg_restaurant
),

fact AS (

    SELECT
        -- Grain key: one row per restaurant, date, and violation
        {{ dbt_utils.generate_surrogate_key([
            'p.restaurant_id',
            'CAST(p.inspection_date AS STRING)',
            "COALESCE(p.violation_code, 'NONE')"
        ]) }} AS inspection_violation_key,

        -- Inspection key: one value per restaurant visit, for COUNT(DISTINCT)
        {{ dbt_utils.generate_surrogate_key([
            'p.restaurant_id',
            'CAST(p.inspection_date AS STRING)'
        ]) }} AS inspection_key,

        COALESCE(d.date_key, '-1') AS inspection_date_key,
        COALESCE(l.location_key, '-1') AS location_key,
        COALESCE(r.restaurant_key, '-1') AS restaurant_key,

        -- No violation cited means violation_code is NULL, which maps to the placeholder
        CASE
            WHEN p.violation_code IS NULL THEN '-1'
            ELSE COALESCE(v.violation_key, '-1')
        END AS violation_key,

        COALESCE(o.outcome_key, '-1') AS outcome_key,

        -- Measures
        p.is_critical,
        p.inspection_score   -- non-additive: use only with COUNT(DISTINCT inspection_key)

    FROM prepared p

    LEFT JOIN dim_date d
        ON CAST(p.inspection_date AS DATE) = d.full_date

    LEFT JOIN dim_location l
        ON p.borough IS NOT DISTINCT FROM l.borough
       AND p.zip     IS NOT DISTINCT FROM l.zip

    LEFT JOIN dim_restaurant r
        ON p.restaurant_id = r.restaurant_id

    LEFT JOIN dim_violation v
        ON p.violation_code = v.violation_code

    LEFT JOIN dim_outcome o
        ON p.grade_code = o.grade_code
       AND p.action_description = o.action_description
       AND p.inspection_type = o.inspection_type

)

SELECT * FROM fact