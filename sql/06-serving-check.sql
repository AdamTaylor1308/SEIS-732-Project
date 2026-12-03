-- 06-serving-check.sql
-- P3 Part 2: independent checks of Serving numbers against Raw. Read-only. Processing location: US.

-- Q3. Expected TN/NE/OK correlations, recalculated from ccr_raw using P1 Query 8 logic.
--     Does not read Curated or Serving. Compare with 05-serve.sql Q2b.
--     Observed: identical to 4 decimals (TN k=2 r_early_to_1990 = 0.3618 in both).
WITH cows AS (
  SELECT agg_level_desc, state_alpha,
         SAFE_CAST(year AS INT64) AS yr,
         SAFE_CAST(REPLACE(TRIM(value), ',', '') AS INT64) AS head
  FROM `ust-seis732.ccr_raw.nass_cattle_jan1`
  WHERE short_desc = 'CATTLE, COWS, BEEF - INVENTORY'
),
chg AS (
  SELECT agg_level_desc, state_alpha, yr,
         IF(LAG(yr) OVER w = yr - 1,
            SAFE_DIVIDE(head - LAG(head) OVER w, LAG(head) OVER w), NULL) AS pct_chg
  FROM cows
  WHERE head IS NOT NULL
  WINDOW w AS (PARTITION BY agg_level_desc, state_alpha ORDER BY yr)
),
rel AS (
  SELECT s.state_alpha, s.yr, s.pct_chg - u.pct_chg AS rel_chg
  FROM chg s
  JOIN chg u ON u.yr = s.yr AND u.agg_level_desc = 'NATIONAL'
  WHERE s.agg_level_desc = 'STATE'
),
mn AS (SELECT yr, rel_chg FROM rel WHERE state_alpha = 'MN')
SELECT x.state_alpha, k AS lead_years,
       COUNT(m.rel_chg) AS n_years,
       ROUND(CORR(x.rel_chg, m.rel_chg), 4) AS r_all,
       ROUND(CORR(IF(m.yr <= 1990, x.rel_chg, NULL), m.rel_chg), 4) AS r_early_to_1990,
       ROUND(CORR(IF(m.yr >  1990, x.rel_chg, NULL), m.rel_chg), 4) AS r_late_after_1990
FROM rel x
CROSS JOIN UNNEST([2, 3]) AS k
JOIN mn m ON m.yr = x.yr + k
WHERE (x.state_alpha IN ('TN','NE') AND k = 2) OR (x.state_alpha = 'OK' AND k = 3)
GROUP BY 1, 2
ORDER BY 1;

-- Q4a. Serving value: Minnesota rel_yoy_chg, 2021-2022.
SELECT year, beef_cows, yoy_chg, us_yoy_chg, rel_yoy_chg
FROM `ust-seis732.ccr_serving.v_state_inventory_annual`
WHERE state_alpha = 'MN' AND year IN (2021, 2022);

-- Q4b. Expected Minnesota 2022 rel_yoy_chg, computed from Raw.
--      Observed: 0.0979 here and in Q4a.
WITH r AS (
  SELECT state_alpha, SAFE_CAST(year AS INT64) AS yr,
         SAFE_CAST(REPLACE(TRIM(value), ',', '') AS INT64) AS head
  FROM `ust-seis732.ccr_raw.nass_cattle_jan1`
  WHERE short_desc = 'CATTLE, COWS, BEEF - INVENTORY'
    AND state_alpha IN ('MN','US') AND year IN ('2021','2022')
)
SELECT
  MAX(IF(state_alpha='MN' AND yr=2021, head, NULL)) AS mn_2021,
  MAX(IF(state_alpha='MN' AND yr=2022, head, NULL)) AS mn_2022,
  MAX(IF(state_alpha='US' AND yr=2021, head, NULL)) AS us_2021,
  MAX(IF(state_alpha='US' AND yr=2022, head, NULL)) AS us_2022,
  MAX(IF(state_alpha='MN' AND yr=2022, head, NULL)) / MAX(IF(state_alpha='MN' AND yr=2021, head, NULL)) - 1
  - (MAX(IF(state_alpha='US' AND yr=2022, head, NULL)) / MAX(IF(state_alpha='US' AND yr=2021, head, NULL)) - 1)
    AS expected_rel_yoy_chg_2022
FROM r;
