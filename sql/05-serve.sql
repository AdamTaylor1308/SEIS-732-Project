-- 05-serve.sql  (Curated -> Serving). Requires 03-curate.sql.
CREATE SCHEMA IF NOT EXISTS `ust-seis732.ccr_serving` OPTIONS(location = 'US');

-- One row per state or national level and year.
CREATE OR REPLACE VIEW `ust-seis732.ccr_serving.v_state_inventory_annual` AS
WITH pivoted AS (
  SELECT s.state_key, s.state_alpha, s.state_name, s.geo_level, d.year,
         MAX(IF(c.class_name = 'Beef cows', f.head_count, NULL))                AS beef_cows,
         MAX(IF(c.class_name = 'Beef replacement heifers', f.head_count, NULL)) AS repl_heifers
  FROM `ust-seis732.ccr_curated.fact_cattle_inventory_jan1` f
  JOIN `ust-seis732.ccr_curated.dim_state`        s USING (state_key)
  JOIN `ust-seis732.ccr_curated.dim_cattle_class` c USING (cattle_class_key)
  JOIN `ust-seis732.ccr_curated.dim_date`         d USING (date_key)
  WHERE f.is_current
  GROUP BY 1, 2, 3, 4, 5
),
cows AS (   -- YoY uses consecutive beef-cow years only (same rule as P1 Query 8)
  SELECT state_key, year,
         IF(LAG(year) OVER w = year - 1,
            SAFE_DIVIDE(beef_cows - LAG(beef_cows) OVER w, LAG(beef_cows) OVER w), NULL) AS yoy_chg
  FROM pivoted
  WHERE beef_cows IS NOT NULL
  WINDOW w AS (PARTITION BY state_key ORDER BY year)
),
joined AS (
  SELECT p.*, SAFE_DIVIDE(p.repl_heifers, p.beef_cows) AS heifer_ratio,  -- NULL if either missing
         c.yoy_chg,
         MAX(IF(p.geo_level = 'NATIONAL', c.yoy_chg, NULL)) OVER (PARTITION BY p.year) AS us_yoy_chg
  FROM pivoted p LEFT JOIN cows c USING (state_key, year)
)
SELECT *, IF(geo_level = 'STATE', yoy_chg - us_yoy_chg, NULL) AS rel_yoy_chg
FROM joined;

-- One row per leader state and lead k (0-3). Mirrors P1 Query 8.
CREATE OR REPLACE TABLE `ust-seis732.ccr_serving.mart_mn_lead_lag` AS
WITH rel AS (
  SELECT state_key, state_alpha, year, rel_yoy_chg
  FROM `ust-seis732.ccr_serving.v_state_inventory_annual`
  WHERE geo_level = 'STATE' AND beef_cows IS NOT NULL
),
mn AS (SELECT state_key, year, rel_yoy_chg FROM rel WHERE state_alpha = 'MN')
SELECT x.state_key AS leader_state_key, x.state_alpha AS leader_state_alpha,
       ANY_VALUE(m.state_key) AS reference_state_key,
       k AS lead_years,
       COUNT(m.rel_yoy_chg) AS n_years,
       ROUND(CORR(x.rel_yoy_chg, m.rel_yoy_chg), 4)                     AS r_all,
       ROUND(CORR(IF(m.year <= 1990, x.rel_yoy_chg, NULL), m.rel_yoy_chg), 4) AS r_early_to_1990,
       ROUND(CORR(IF(m.year >  1990, x.rel_yoy_chg, NULL), m.rel_yoy_chg), 4) AS r_late_after_1990,
       'As of Jan 1, 2022' AS data_as_of,
       'Candidate signal, not a forecast' AS signal_note
FROM rel x
CROSS JOIN UNNEST([0, 1, 2, 3]) AS k
JOIN mn m ON m.year = x.year + k
WHERE x.state_alpha != 'MN'
GROUP BY 1, 2, 4
HAVING n_years >= 30;
