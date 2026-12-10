-- Fact table for DOT 311 service requests

WITH stg_311 AS (
    SELECT * FROM {{ ref('stg_nyc_311_dot') }}
),

prepared AS (

    SELECT
        request_id,
        created_date,
        closed_date,
        zip,
        borough,
        complaint_type,
        CASE
            WHEN descriptor IS NULL OR TRIM(descriptor) = '' THEN 'NONE'
            ELSE TRIM(descriptor)
        END AS descriptor,
        UPPER(TRIM(status)) AS status
    FROM stg_311
    -- same required-field rules as the dimensions, so no key is null
    WHERE request_id IS NOT NULL
      AND created_date IS NOT NULL
      AND complaint_type IS NOT NULL

),

keyed AS (

    SELECT
        request_id,

        -- date keys (YYYYMMDD integers, matching dim_date)
        CAST(FORMAT_DATE('%Y%m%d', CAST(created_date AS DATE)) AS INT64) AS created_date_key,
        CASE
            WHEN closed_date IS NULL THEN -1
            ELSE CAST(FORMAT_DATE('%Y%m%d', CAST(closed_date AS DATE)) AS INT64)
        END AS closed_date_key,

        -- same location key as dim_location
        CASE
            WHEN zip IS NULL AND borough IS NULL THEN '-1'
            ELSE {{ dbt_utils.generate_surrogate_key(['borough', 'zip']) }}
        END AS location_key,

        -- same complaint key as dim_complaint_type
        {{ dbt_utils.generate_surrogate_key(['complaint_type', 'descriptor']) }} AS complaint_type_key,

        -- measures
        UPPER(status) = 'CLOSED' AS is_closed,
        -- Days to close, including fractions of a day. NULL when the request is still open.
        TIMESTAMP_DIFF(closed_date, created_date, MINUTE) / 1440.0 AS resolution_days

    FROM prepared

)

SELECT * FROM keyed