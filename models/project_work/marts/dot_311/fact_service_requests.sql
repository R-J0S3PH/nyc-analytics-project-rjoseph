-- Fact table: DOT 311 service requests
-- Grain: one row per service request (request_id, deduplicated in staging)

WITH stg_311 AS (
    SELECT * FROM {{ ref('stg_nyc_311_dot') }}
    WHERE request_id IS NOT NULL
      AND created_date IS NOT NULL
),

-- Dimensions, read once each
dim_date AS (
    SELECT date_key, full_date FROM {{ ref('dim_date') }}
),

dim_location AS (
    SELECT location_key, borough, zip FROM {{ ref('dim_location') }}
),

dim_complaint_type AS (
    SELECT complaint_type_key, complaint_type, descriptor FROM {{ ref('dim_complaint_type') }}
),

-- Clean the columns used for joining, matching the dimension logic
prepared AS (
    SELECT
        request_id,
        created_date,
        closed_date,
        borough,
        zip,
        complaint_type,
        CASE
            WHEN descriptor IS NULL OR TRIM(descriptor) = '' THEN 'NONE'
            ELSE TRIM(descriptor)
        END AS descriptor,
        UPPER(TRIM(status)) AS status
    FROM stg_311
),

fact AS (

    SELECT
        -- Fact's own key, from the grain
        {{ dbt_utils.generate_surrogate_key(['p.request_id']) }} AS service_request_key,

        -- Degenerate dimension: business identifier
        p.request_id,

        -- Open requests have no closed date, so they map to the placeholder
        COALESCE(created_d.date_key, '-1') AS created_date_key,
        COALESCE(closed_d.date_key, '-1') AS closed_date_key,

        -- IS NOT DISTINCT FROM matches NULL to NULL, so rows with no zip still find their location
        COALESCE(l.location_key, '-1') AS location_key,

        COALESCE(ct.complaint_type_key, '-1') AS complaint_type_key,

        -- Measures
        p.status = 'CLOSED' AS is_closed,
        TIMESTAMP_DIFF(p.closed_date, p.created_date, MINUTE) / 1440.0 AS resolution_days

    FROM prepared p

    LEFT JOIN dim_date created_d
        ON CAST(p.created_date AS DATE) = created_d.full_date
    LEFT JOIN dim_date closed_d
        ON CAST(p.closed_date AS DATE) = closed_d.full_date

    LEFT JOIN dim_location l
        ON p.borough IS NOT DISTINCT FROM l.borough
       AND p.zip     IS NOT DISTINCT FROM l.zip

    LEFT JOIN dim_complaint_type ct
        ON p.complaint_type IS NOT DISTINCT FROM ct.complaint_type
       AND p.descriptor     IS NOT DISTINCT FROM ct.descriptor

)

SELECT * FROM fact