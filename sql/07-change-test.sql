-- 07-change-test.sql
-- P3 Part 3: same-input rerun check, then change one value in a test copy of Raw, trace it, and restore.
-- Processing location: US. Run each statement separately and record the output.
-- Changed value: Minnesota beef cows, Jan 1 2021: '335,000' -> '324,950' (-3%) -> restored to '335,000'.

-- 1. Save baselines of Serving before any rerun or change.
CREATE OR REPLACE TABLE `ust-seis732.ccr_serving.p3_baseline_mart` AS
SELECT * FROM `ust-seis732.ccr_serving.mart_mn_lead_lag`;

CREATE OR REPLACE TABLE `ust-seis732.ccr_serving.p3_baseline_view` AS
SELECT * FROM `ust-seis732.ccr_serving.v_state_inventory_annual`;

-- 2. Confirm a step actually rebuilt the mart: last_modified must be later than the baseline.
SELECT table_id, TIMESTAMP_MILLIS(last_modified_time) AS last_modified
FROM `ust-seis732.ccr_serving.__TABLES__`
WHERE table_id IN ('mart_mn_lead_lag', 'p3_baseline_mart');

-- 3. Compare the mart with the baseline. Same input: expected 196 / 196 / 0 changed rows.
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

-- 4. Make the test copy of the input table and record the original value.
CREATE OR REPLACE TABLE `ust-seis732.ccr_raw.nass_cattle_jan1_test` AS
SELECT * FROM `ust-seis732.ccr_raw.nass_cattle_jan1`;

SELECT value, LENGTH(value) AS len
FROM `ust-seis732.ccr_raw.nass_cattle_jan1_test`
WHERE state_alpha = 'MN' AND short_desc = 'CATTLE, COWS, BEEF - INVENTORY' AND year = '2021';
-- Observed: '335,000', length 7.

-- 5. Change one value (-3%). Expected: 1 row modified.
UPDATE `ust-seis732.ccr_raw.nass_cattle_jan1_test`
SET value = '324,950'
WHERE state_alpha = 'MN' AND short_desc = 'CATTLE, COWS, BEEF - INVENTORY' AND year = '2021';

-- Then point 03-curate.sql (4 Raw references) and 04-acceptance.sql (Check 1 raw CTE)
-- at ccr_raw.nass_cattle_jan1_test and run 03 -> 04 -> 05. Do not rerun 02.
-- Expected Check 2 (beef cows): 102 / 103 match, max difference 10,050.

-- 6. Curated after the change. Expected: 324950.
SELECT d.year, f.head_count AS curated_after
FROM `ust-seis732.ccr_curated.fact_cattle_inventory_jan1` f
JOIN `ust-seis732.ccr_curated.dim_state` s USING (state_key)
JOIN `ust-seis732.ccr_curated.dim_cattle_class` c USING (cattle_class_key)
JOIN `ust-seis732.ccr_curated.dim_date` d USING (date_key)
WHERE s.state_alpha = 'MN' AND c.class_name = 'Beef cows' AND d.year = 2021;

-- 7. Serving view rows that changed, before vs after. Expected: MN 2021 and 2022 only.
SELECT a.state_alpha, a.year,
       b.beef_cows    AS beef_cows_before,    a.beef_cows    AS beef_cows_after,
       b.heifer_ratio AS heifer_ratio_before, a.heifer_ratio AS heifer_ratio_after,
       b.yoy_chg      AS yoy_before,          a.yoy_chg      AS yoy_after,
       b.rel_yoy_chg  AS rel_before,          a.rel_yoy_chg  AS rel_after
FROM `ust-seis732.ccr_serving.p3_baseline_view` b
JOIN `ust-seis732.ccr_serving.v_state_inventory_annual` a USING (state_key, year)
WHERE b.beef_cows    IS DISTINCT FROM a.beef_cows
   OR b.heifer_ratio IS DISTINCT FROM a.heifer_ratio
   OR b.yoy_chg      IS DISTINCT FROM a.yoy_chg
   OR b.rel_yoy_chg  IS DISTINCT FROM a.rel_yoy_chg
ORDER BY a.state_alpha, a.year;

-- 8. Mart rows that changed, before vs after.
SELECT b.leader_state_alpha, lead_years, b.n_years AS n_before, a.n_years AS n_after,
       b.r_all AS r_all_before, a.r_all AS r_all_after, ROUND(a.r_all - b.r_all, 4) AS d_all,
       b.r_early_to_1990 AS early_before, a.r_early_to_1990 AS early_after,
       b.r_late_after_1990 AS late_before, a.r_late_after_1990 AS late_after,
       ROUND(a.r_late_after_1990 - b.r_late_after_1990, 4) AS d_late
FROM `ust-seis732.ccr_serving.p3_baseline_mart` b
JOIN `ust-seis732.ccr_serving.mart_mn_lead_lag` a USING (leader_state_key, lead_years)
WHERE b.r_all IS DISTINCT FROM a.r_all
   OR b.r_early_to_1990 IS DISTINCT FROM a.r_early_to_1990
   OR b.r_late_after_1990 IS DISTINCT FROM a.r_late_after_1990
ORDER BY ABS(a.r_all - b.r_all) DESC;

-- 9. Summary of mart changes.
-- Observed: 196 compared, 196 changed, 14 with |d_all| >= 0.01, max |d_all| 0.0182,
-- max |d_early| 0, max |d_late| 0.0702, max |d_n| 0.
WITH d AS (
  SELECT a.r_all - b.r_all                         AS d_all,
         a.r_early_to_1990 - b.r_early_to_1990     AS d_early,
         a.r_late_after_1990 - b.r_late_after_1990 AS d_late,
         a.n_years - b.n_years                     AS d_n
  FROM `ust-seis732.ccr_serving.p3_baseline_mart` b
  JOIN `ust-seis732.ccr_serving.mart_mn_lead_lag` a USING (leader_state_key, lead_years)
)
SELECT COUNT(*)                           AS rows_compared,
       COUNTIF(d_all != 0 OR d_late != 0) AS rows_changed,
       COUNTIF(ABS(d_all) >= 0.01)        AS rows_d_all_ge_001,
       ROUND(MAX(ABS(d_all)), 4)          AS max_abs_d_all,
       ROUND(MAX(ABS(d_early)), 4)        AS max_abs_d_early,
       ROUND(MAX(ABS(d_late)), 4)         AS max_abs_d_late,
       MAX(ABS(d_n))                      AS max_abs_d_n
FROM d;

-- 10. Candidate leaders before vs after.
SELECT b.leader_state_alpha, lead_years,
       b.r_all AS r_all_before, a.r_all AS r_all_after,
       b.r_early_to_1990 AS early_before, a.r_early_to_1990 AS early_after,
       b.r_late_after_1990 AS late_before, a.r_late_after_1990 AS late_after
FROM `ust-seis732.ccr_serving.p3_baseline_mart` b
JOIN `ust-seis732.ccr_serving.mart_mn_lead_lag` a USING (leader_state_key, lead_years)
WHERE (b.leader_state_alpha IN ('TN','NE') AND lead_years = 2)
   OR (b.leader_state_alpha = 'OK' AND lead_years = 3);

-- 11. Restore the original value. Expected: 1 row modified.
UPDATE `ust-seis732.ccr_raw.nass_cattle_jan1_test`
SET value = '335,000'
WHERE state_alpha = 'MN' AND short_desc = 'CATTLE, COWS, BEEF - INVENTORY' AND year = '2021';

-- Then rerun 03 -> 04 -> 05 and run step 2 (last_modified), step 3 (expected 0 changed rows),
-- step 7 (expected no rows) and Check 2 (expected 103 / 103).
-- Finally, point 03 and 04 back at ccr_raw.nass_cattle_jan1.
