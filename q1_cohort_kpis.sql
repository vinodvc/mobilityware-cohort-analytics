-- ============================================================
-- QUERY 1: Install Cohort KPIs by Install Date & Platform
-- MobilityWare UA Analytics | Author: Vinod Kunapuli
--
-- Computes: D1/D7/D30 retention, cumulative conversion,
--           ARPU, and ARPPU per install cohort
--
-- Design: Per-user CTE pattern prevents N×M row multiplication
-- from cross-joining login and purchase tables simultaneously.
-- ============================================================

WITH installs AS (
    -- Earliest login date = install date (Day 0 per spec)
    SELECT
        deviceid,
        TO_DATE(MIN(login_time)) AS install_date
    FROM player_login
    GROUP BY 1
),

install_platform AS (
    -- Platform at install captured from first login row only.
    -- ROW_NUMBER avoids MAX/MIN ambiguity on platform string
    -- if a device appears on multiple platforms.
    SELECT deviceid, platform
    FROM (
        SELECT
            pl.deviceid,
            pl.platform,
            ROW_NUMBER() OVER (
                PARTITION BY pl.deviceid
                ORDER BY pl.login_time
            ) AS rn
        FROM player_login pl
    )
    WHERE rn = 1
),

base AS (
    -- Join install date + platform into single base table
    SELECT
        i.deviceid,
        i.install_date,
        ip.platform
    FROM installs i
    JOIN install_platform ip USING (deviceid)
),

user_flags AS (
    -- -------------------------------------------------------
    -- CORE PATTERN: Collapse each user to exactly ONE row
    -- before any aggregation. This prevents N×M inflation.
    --
    -- Retention: binary flag if user logged in on exactly day N
    -- Conversion: binary flag if user purchased within day 0–N
    -- Revenue: total purchase value (COALESCE → 0 for non-payers)
    -- -------------------------------------------------------
    SELECT
        b.deviceid,
        b.install_date,
        b.platform,

        -- RETENTION: point-in-time (did user log in on exactly day N?)
        MAX(IFF(DATEDIFF('day', b.install_date, TO_DATE(pl.login_time)) = 1,  1, 0)) AS retained_d1,
        MAX(IFF(DATEDIFF('day', b.install_date, TO_DATE(pl.login_time)) = 7,  1, 0)) AS retained_d7,
        MAX(IFF(DATEDIFF('day', b.install_date, TO_DATE(pl.login_time)) = 30, 1, 0)) AS retained_d30,

        -- CONVERSION: cumulative (any purchase from day 0 through day N)
        MAX(IFF(DATEDIFF('day', b.install_date, TO_DATE(pp.purchase_time)) BETWEEN 0 AND 1,  1, 0)) AS converted_d1,
        MAX(IFF(DATEDIFF('day', b.install_date, TO_DATE(pp.purchase_time)) BETWEEN 0 AND 7,  1, 0)) AS converted_d7,
        MAX(IFF(DATEDIFF('day', b.install_date, TO_DATE(pp.purchase_time)) BETWEEN 0 AND 30, 1, 0)) AS converted_d30,

        -- REVENUE: total lifetime purchase value per user
        -- COALESCE ensures non-payers contribute $0 (not NULL/excluded)
        COALESCE(SUM(pp.purchase_value), 0) AS total_revenue,

        -- PAYER FLAG: 1 if user made any purchase, else 0
        MAX(IFF(pp.purchase_value IS NOT NULL, 1, 0)) AS is_payer

    FROM base b
    LEFT JOIN player_login pl
        ON b.deviceid = pl.deviceid
    LEFT JOIN player_purchases pp
        ON b.deviceid = pp.deviceid

    GROUP BY 1, 2, 3
)

-- ============================================================
-- FINAL COHORT ROLLUP
-- Aggregate per-user flags to cohort level (install_date × platform)
-- AVG(binary_flag) directly returns the rate — no manual division needed
-- ============================================================
SELECT
    install_date,
    platform,
    COUNT(DISTINCT deviceid)        AS cohort_size,

    -- Retention rates (point-in-time)
    AVG(retained_d1)                AS d1_retention_rate,
    AVG(retained_d7)                AS d7_retention_rate,
    AVG(retained_d30)               AS d30_retention_rate,

    -- Conversion rates (cumulative)
    AVG(converted_d1)               AS d1_conversion_rate,
    AVG(converted_d7)               AS d7_conversion_rate,
    AVG(converted_d30)              AS d30_conversion_rate,

    -- ARPU: revenue / ALL users (non-payers included at $0)
    SUM(total_revenue) / COUNT(DISTINCT deviceid) AS arpu,

    -- ARPPU: revenue / PAYING users only
    -- NULLIF prevents divide-by-zero when cohort has zero payers
    SUM(total_revenue) / NULLIF(SUM(is_payer), 0) AS arppu

FROM user_flags
GROUP BY 1, 2
ORDER BY install_date, platform;
