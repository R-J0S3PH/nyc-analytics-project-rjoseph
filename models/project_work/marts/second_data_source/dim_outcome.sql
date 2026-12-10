-- Inspection outcome dimension: grade, action, and inspection type combined.

WITH stg_restaurant AS (
    SELECT * FROM {{ ref('stg_nyc_restaurant_inspections') }}
),

distinct_outcomes AS (

    SELECT DISTINCT
        COALESCE(grade, 'NONE') AS grade_code,
        COALESCE(inspection_action, 'NONE') AS action_description,
        COALESCE(inspection_type, 'NONE') AS inspection_type
    FROM stg_restaurant

),

outcome_dimension AS (

    SELECT
        {{ dbt_utils.generate_surrogate_key(['grade_code', 'action_description', 'inspection_type']) }} AS outcome_key,
        grade_code,
        CASE grade_code
            WHEN 'A' THEN 'Grade A'
            WHEN 'B' THEN 'Grade B'
            WHEN 'C' THEN 'Grade C'
            WHEN 'P' THEN 'Grade pending (initial inspection)'
            WHEN 'Z' THEN 'Grade pending (reinspection)'
            WHEN 'N' THEN 'Not yet graded'
            ELSE 'No grade recorded'
        END AS grade_description,
        action_description,
        inspection_type
    FROM distinct_outcomes

),

null_placeholder AS (

    SELECT
        '-1' AS outcome_key,
        CAST(NULL AS STRING) AS grade_code,
        CAST(NULL AS STRING) AS grade_description,
        CAST(NULL AS STRING) AS action_description,
        CAST(NULL AS STRING) AS inspection_type

)

SELECT * FROM outcome_dimension
UNION ALL
SELECT * FROM null_placeholder