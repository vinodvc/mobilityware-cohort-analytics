-- ============================================================
-- QUERY 2: 7-Day Rolling Revenue & ARPPU per Cohort
-- MobilityWare UA Analytics | Author: Vinod Kunapuli
--
-- Uses Snowflake window functions to compute rolling 7-day
-- revenue and ARPPU for cohort trend analysis in Power BI.
-- ============================================================

WITH daily_cohort_revenue AS (
    -- Aggregate daily revenue and payer count per cohort
    SELECT
        TO_DATE(MIN(pl.login_time))             AS install_date,
        TO_DATE(pp.purchase_time)               AS purchase_date,
        COUNT(DISTINCT pp.deviceid)             AS daily_payers,
        SUM(pp.purchase_value)                  AS daily_revenue
    FROM player_purchases pp
    JOIN player_login pl
        ON pp.deviceid = pl.deviceid
    GROUP BY
        install_date,
        purchase_date
),

rolling AS (
    SELECT
        install_date,
        purchase_date,
        daily_revenue,
        daily_payers,

        -- 7-day rolling revenue window
        SUM(daily_revenue) OVER (
            PARTITION BY install_date
            ORDER BY purchase_date
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        ) AS rolling_7d_revenue,

        -- 7-day rolling payer count
        SUM(daily_payers) OVER (
            PARTITION BY install_date
            ORDER BY purchase_date
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        ) AS rolling_7d_payers

    FROM daily_cohort_revenue
)

SELECT
    install_date,
    purchase_date,
    rolling_7d_revenue,
    rolling_7d_payers,

    -- Rolling ARPPU: NULLIF prevents divide-by-zero on days with 0 payers
    rolling_7d_revenue / NULLIF(rolling_7d_payers, 0) AS rolling_7d_arppu,

    -- Day number since install for x-axis in Power BI
    DATEDIFF('day', install_date, purchase_date)       AS days_since_install

FROM rolling
ORDER BY install_date, purchase_date;
