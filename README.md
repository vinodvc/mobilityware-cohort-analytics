# MobilityWare — Player Cohort Analytics & UA Reporting

![Snowflake](https://img.shields.io/badge/Snowflake-SQL-29B5E8) ![PowerBI](https://img.shields.io/badge/Power%20BI-Visualization-F2C811) ![Domain](https://img.shields.io/badge/Domain-Game%20Analytics-purple) ![Status](https://img.shields.io/badge/Status-Production-brightgreen)

## Overview

Production-grade cohort analytics pipeline built for MobilityWare's User Acquisition (UA) team in Snowflake SQL. Computes install cohort KPIs — D1/D7/D30 retention, cumulative conversion, ARPU, and ARPPU — across millions of player records, broken out by install date and platform. Visualized in Power BI for UA team reporting.

**Key Result:** Eliminated silent revenue aggregation bugs from login-purchase cross-joins that were inflating cohort revenue figures across UA reports.

---

## Problem Statement

A naive cohort join — linking the cohort table directly to both `player_login` and `player_purchases` simultaneously — creates a silent but serious bug: if a user has **N logins** and **M purchases**, the cross-join produces **N×M rows**, inflating `SUM(purchase_value)` without any error or warning.

This project solved that with a **per-user CTE architecture** that collapses each user to a single row before any aggregation.

---

## Metric Definitions

| Metric | Definition |
|---|---|
| Install Date | `TO_DATE(MIN(login_time))` — first ever login = Day 0 |
| Platform | From first login row via `ROW_NUMBER()`, not `MIN/MAX` |
| D1/D7/D30 Retention | `DATEDIFF = exactly 1, 7, or 30` — point-in-time |
| D1/D7/D30 Conversion | Cumulative `BETWEEN 0 AND N` — any purchase through day N |
| ARPU | Revenue / all cohort users (non-payers contribute $0 via `COALESCE`) |
| ARPPU | Revenue / paying users only (`NULLIF` prevents divide-by-zero) |

---

## Architecture — Per-User CTE Pattern

```
installs CTE       → earliest login date per user (install date)
install_platform   → platform at install via ROW_NUMBER()
base               → join installs + platform
user_flags CTE     → one row per user: binary retention + conversion flags
cohort_rollup      → aggregate to cohort level: rates, ARPU, ARPPU
```

This pattern guarantees exactly **one row per user** before any aggregation — eliminating the N×M row multiplication bug entirely.

---

## SQL Queries

### Query 1 — Install Cohort KPIs by Date & Platform
See: [`sql/q1_cohort_kpis.sql`](sql/q1_cohort_kpis.sql)

Computes D1/D7/D30 retention rates, conversion rates, ARPU, and ARPPU per cohort using the per-user CTE architecture.

### Query 2 — 7-Day Rolling Revenue & ARPPU
See: [`sql/q2_rolling_revenue.sql`](sql/q2_rolling_revenue.sql)

Uses Snowflake window functions to compute 7-day rolling revenue and ARPPU per cohort for trend analysis.

---

## Tech Stack

| Component | Tool |
|---|---|
| Data Warehouse | Snowflake |
| Query Language | Snowflake SQL (CTEs, Window Functions) |
| Visualization | Power BI |
| Domain | Mobile Game Analytics / UA |

---

## Project Structure

```
mobilityware-cohort-analytics/
├── sql/
│   ├── q1_cohort_kpis.sql        # D1/D7/D30 retention, conversion, ARPU, ARPPU
│   └── q2_rolling_revenue.sql    # 7-day rolling revenue & ARPPU windows
├── powerbi/
│   └── cohort_dashboard.md       # Power BI dashboard documentation
├── docs/
│   └── metric_definitions.md     # Full metric definitions & assumptions
└── README.md
```

---

## Key Design Decisions

**Why per-user grain first?**
Joining cohort → login → purchases simultaneously creates N×M row multiplication. Collapsing to one row per user first eliminates this entirely.

**Why ROW_NUMBER() for platform, not MIN/MAX?**
`MIN/MAX` on a string platform field is ambiguous when a device appears across multiple platforms. `ROW_NUMBER()` on `login_time` gives the exact platform at install.

**Why COALESCE for ARPU?**
Non-payers must contribute $0 to the denominator — not be excluded. Excluding them inflates ARPU and misrepresents monetization efficiency.

**Why NULLIF for ARPPU?**
`ARPPU = Revenue / paying_users`. When a cohort has zero payers, `NULLIF(SUM(payers), 0)` returns NULL instead of divide-by-zero error.

---

## Author

**Vinod Kunapuli** — Data Scientist  
[LinkedIn](https://www.linkedin.com/in/vc55) | [GitHub](https://github.com/vinodvc)
