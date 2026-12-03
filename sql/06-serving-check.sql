Q3. Expected values, calculated from Raw (does not read Curated or Serving)
-- Independent recalculation of the mart correlations from ccr_raw, using P1 Query 8 logic.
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
Compare Q3 with Q2b. They should match to 4 decimals. In the build note, record TN k=2 r_early_to_1990 as your "one number."

Q4. Field trace for Minnesota 2022, extended to Serving (for the "extend one explanation" part)
-- Serving value
SELECT year, beef_cows, yoy_chg, us_yoy_chg, rel_yoy_chg
FROM `ust-seis732.ccr_serving.v_state_inventory_annual`
WHERE state_alpha = 'MN' AND year IN (2021, 2022);

-- Expected, computed by hand from Raw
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
Check the national row's state_alpha first (SELECT DISTINCT state_alpha FROM ccr_raw... WHERE agg_level_desc='NATIONAL'). If it isn't 'US', change it in both places.

---

Step 3: Part 3A, same-input rerun

Q5. Save baselines (before anything is rerun)
CREATE OR REPLACE TABLE `ust-seis732.ccr_serving.p3_baseline_mart` AS
SELECT * FROM `ust-seis732.ccr_serving.mart_mn_lead_lag`;

CREATE OR REPLACE TABLE `ust-seis732.ccr_serving.p3_baseline_view` AS
SELECT * FROM `ust-seis732.ccr_serving.v_state_inventory_annual`;

Then rerun the full pipeline: 02-ingest.sql → 03-curate.sql → 04-acceptance.sql → 05-serve.sql. Confirm 10,143 Raw rows and load_time 2022-01-31 15:05:53, and note the new extracted_at.

Q6. Compare with the baseline (expected: equal row counts and 0 changed rows)
SELECT
  (SELECT COUNT(*) FROM `ust-seis732.ccr_serving.p3_baseline_mart`) AS baseline_rows,
  (SELECT COUNT(*) FROM `ust-seis732.ccr_serving.mart_mn_lead_lag`) AS current_rows,
  (SELECT COUNT(*)
     FROM `ust-seis732.ccr_serving.p3_baseline_mart` b
     FULL JOIN `ust-seis732.ccr_serving.mart_mn_lead_lag` a USING (leader_state_key, lead_years)
     WHERE b.n_years IS DISTINCT FROM a.n_years
        OR b.r_all IS DISTINCT FROM a.r_all
        OR b.r_early_to_1990 IS DISTINCT FROM a.r_early_to_1990
        OR b.r_late_after_1990 IS DISTINCT FROM a.r_late_after_1990) AS changed_rows;
