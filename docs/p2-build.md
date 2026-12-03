# P2 Build

## 1. Establish the input and run ingestion

### Audience and primary analytical question
  - **Audience:** Minnesota cow-calf producers.
  - **Primary Question:** Which states' beef cow herd changes run 1–3 years ahead of Minnesota's, so Minnesota producers can watch them as an early signal?

### What P2 builds
  - **Raw:** `ccr_raw.nass_cattle_jan1`, the in-scope source rows copied unchanged, plus an `extracted_at` column
  - **Curated:**
    - `ccr_curated.dim_state`, `ccr_curated.dim_cattle_class` and `ccr_curated.dim_date`, with surrogate keys.
    - `ccr_curated.fact_cattle_inventory_jan1`, one row per state or national level, cattle class and year, with `value` converted to a whole-number `head_count`
  - **Supports P3:** the year-over-year changes and Minnesota lead-lag correlations built in Serving

**Deferred to P3:**
- The national calf price table (`nass_calf_price_us`). Prices are context for producers, not an input to the lead-lag analysis, and the series is national only and ends in 2021.
- The Serving view and lead-lag mart.
- The simulated-revision history test.

### Changes from P1
#### Layers
  - Adding "ccr_" (cattle cycle review) in front of P1 dataset names to improve readability
    - `ust-seis732.raw.nass_cattle_jan1` -> `ust-seis732.ccr_raw.nass_cattle_jan1`
    - `ust-seis732.cur.dim_state` -> `ust-seis732.ccr_curated.dim_state`
    - `ust-seis732.cur.dim_cattle_class` -> `ust-seis732.ccr_curated.dim_cattle_class`
    - `ust-seis732.cur.dim_date` -> `ust-seis732.ccr_curated.dim_date`
    - `ust-seis732.cur.fact_cattle_inventory_jan1` -> `ust-seis732.ccr_curated.fact_cattle_inventory_jan1`
    - `ust-seis732.srv.v_state_inventory_annual` -> `ust-seis732.ccr_serving.v_state_inventory_annual`
    - `ust-seis732.srv.mart_mn_lead_lag` -> `ust-seis732.ccr_serving.mart_mn_lead_lag`

### Source, objects/files, subsets
  - **Source table:** `bigquery-public-data.usda_nass_agriculture.animals_products` (all columns STRING).
  - **Series:** `CATTLE, COWS, BEEF - INVENTORY` and `CATTLE, HEIFERS, GE 500 LBS, BEEF REPLACEMENT - INVENTORY`
  - **Filters:** `reference_period_desc = 'FIRST OF JAN'`, `source_desc = 'SURVEY'`, `domaincat_desc = 'NOT SPECIFIED'`, `agg_level_desc IN ('STATE', 'NATIONAL')`, `commodity_desc = 'CATTLE'`
  - **Usable Years:** 1920-2022
  - **Google Cloud Project:** ust-seis732
  - **Location:** US
  - **Raw table name:** `ust-seis732.ccr_raw.nass_cattle_jan1`

### ccr_raw
- [02-ingest.sql](../sql/02-ingest.sql) shows the creation of the `ccr_raw` dataset, and `ccr_raw.nass_cattle_jan1` table
  - **One row represents:** one NASS Jan 1 head count for one cattle class, one state or national level, and one year.
    - Source datatypes are kept as string, 
    - This is the raw table, so even if rows have missing or incomplete data, they're still kept
    - The raw table is subject to being replaced by reruns, so versioning will be handled at the curated level

### [02-ingest.sql](../sql/02-ingest.sql) Run Results
  - Ran on 2026-11-20 in `ust-seis732`, processing location US

| Series | Expected rows (P1) | Observed rows | First year | Last year | Geographies |
|---|---|---|---|---|---|
| `CATTLE, COWS, BEEF - INVENTORY` | 5,126 | 5,126 | 1920 | 2022 | 51 |
| `CATTLE, HEIFERS, GE 500 LBS, BEEF REPLACEMENT - INVENTORY` | 5,017 | 5,017 | 1920 | 2022 | 51 |
| **Total** | **10,143** | **10,143** | 1920 | 2022 | 51 |

| Reproducibility detail | Value |
|---|---|
| Source dataset "Data Updated On" | 2023-03-18 |
| Newest source `load_time` in the copied rows | 2022-01-31 15:05:53 |
| `extracted_at` (this run) | 2026-11-20 19:22:28 UTC |

- If the total row count is not **10,143** or `load_time` is not 2022-01-31 15:05:53: Google has refreshed the source
- The public table can't be pinned to a version, so these two values are how a later run detects a change

## 2. Build Curated at the intended grain
  - [03-curate.sql](../sql/03-curate.sql) shows the creation of `ccr_curated.dim_state`, `ccr_curated.dim_cattle_class`, `ccr_curated.dim_date`, and `ccr_curated.fact_cattle_inventory_jan1`
  - **One row represents:** one January 1 head count for one cattle class, one state or the national level, and one year
  - **Composite key:** `state_key` + `cattle_class_key` + `date_key` + `source_load_ts`. Only one row per state, class and date may be current. P2 has one load, so the first three are unique.

### Rules for types, missing values, repeats and relationships
  - **Type conversion:** `value` is text with commas (e.g. "360,000"). It is converted with `SAFE_CAST(REPLACE(TRIM(value), ',', '') AS INT64)`. [P1 Query 4](../sql/01_source_profile.sql) showed all 10,143 values convert, and the Curated build has 0 NULL head counts
  - **Repeated Rows:** No dedup rule is applied, because Query 2 found no repeated keys. Acceptance check 1 confirms this in Curated
  - **Missing values:** The 109 state-years with beef cows but no heifers are absent rows, not NULL values, so nothing is removed. The heifer ratio handles the gap later at the `ccr_serving` level
  - **Relationships:** Each fact row finds `state_key`, `cattle_class_key` and `date_key` from the dimensions. The national row needs a matching `dim_state` row

### [03-curate.sql](../sql/03-curate.sql) Run Results
  - Ran on 2026-11-20 in `ust-seis732`, processing location US

| Object | Expected | Observed |
|---|---|---|
| `dim_state` | 51 (50 states + US) | 51 |
| `dim_cattle_class` | 2 | 2 |
| `dim_date` | 103 (1920–2022) | 103 |
| `fact_cattle_inventory_jan1` | 10,143 (= Raw) | 10,143 |
| NULL `head_count` | 0 | 0 |

The joins to the dimensions neither dropped nor duplicated rows: fact rows = Raw rows.

### Field trace: `value` → `head_count`
| Step | Field / rule | Minnesota beef cows, Jan 1 2022 |
|---|---|---|
| Source | `animals_products.value` (STRING) | "360,000" |
| Raw | `nass_cattle_jan1.value`, copied unchanged | "360,000" |
| Curated | `head_count = SAFE_CAST(REPLACE(TRIM(value), ',', '') AS INT64)` | 360000 |
| Serving (*planned, P3*) | `rel_yoy_chg` in `v_state_inventory_annual` → `mart_mn_lead_lag` | — |
| Audience output (*planned*) | Candidate leader states for Minnesota producers | — |

Trace query: bottom of [03-curate.sql](../sql/03-curate.sql)

## 3. Run and interpret two acceptance checks

Checks: [04-acceptance.sql](../sql/04-acceptance.sql). Run on 2026-11-20 after [03-curate.sql](../sql/03-curate.sql).

| Risk and affected result | Check code | Expected result and why | Observed result | Interpretation or action |
|---|---|---|---|---|
| **Grain and relationships:** two current rows for one key, a fact row with no dimension match, or a Raw row lost in the join would inflate or drop head counts in every downstream result. | `04-acceptance.sql`, Check 1 | 0 duplicate current keys; 0 fact rows missing a dimension; current fact rows = Raw rows = 10,143; 0 Raw rows missing from Curated; 0 head-count mismatches. Raw is the independent reference: every Raw row should reach Curated once, with the same value. | 0; 0; 10,143 = 10,143; 0; 0 | Pass. Every Raw row reached Curated exactly once, attached to the correct state, class and year, with the same head count. No action needed. |
| **Meaning of the national row:** the lead-lag analysis subtracts the U.S. change. If the Curated U.S. row ≠ the sum of the states, relative changes shift and the wrong states could look like leaders. | `04-acceptance.sql`, Check 2 | 103 of 103 years match for each class, 0 mismatches, max difference 0. P1 Query 6 found an exact match in the source, so Curated should preserve it. | Beef cows: 103 / 103, max diff 0. Heifers: 103 / 103, max diff 0. | Pass. Curated preserves the source's national reconciliation, so the U.S. row can be used to remove the national trend in P3. No action needed. |

**Revision from P1:** P1's Risk 2 check relied on Serving objects (year-over-year gaps, reproducing TN/NE/OK, output labels), which are built in P3. In P2, the U.S. = sum-of-states part is tested on Curated; the remaining Risk 2 checks stay planned for P3.

## 4. Make the run reproducible and record the next step

### Execution order
Run in processing location **US**, in project `ust-seis732` (given permissions are granted, replace `ust-seis732` with your own BigQuery project ID). Check the bytes estimate before each run.

| Step | File | What it does | Requires | Changes |
|---|---|---|---|---|
| 1 | [02-ingest.sql](../sql/02-ingest.sql) | Creates `ccr_raw` and copies the filtered source rows into `ccr_raw.nass_cattle_jan1`, then verifies the load | Read access to `bigquery-public-data.usda_nass_agriculture` (publicly available) | `CREATE SCHEMA IF NOT EXISTS` (no change if present); `CREATE OR REPLACE TABLE` **replaces** Raw and resets `extracted_at` |
| 2 | [03-curate.sql](../sql/03-curate.sql) | Creates `ccr_curated`, the three dimensions and the fact table, then verifies the build | `ccr_raw.nass_cattle_jan1` from step 1 | Every table uses `CREATE OR REPLACE`, so Curated is **rebuilt from Raw** each run. The trace query at the bottom is read-only and scans the public source (~940 MB), so run it separately. |
| 3 | [04-acceptance.sql](../sql/04-acceptance.sql) | Runs Check 1 (grain and relationships) and Check 2 (U.S. = sum of states) | All four Curated tables from step 2 | Read-only; changes nothing. Run each check separately. |
| 4 | [05-serve.sql](../sql/05-serve.sql) | Creates `ccr_serving`, the view `v_state_inventory_annual` and the table `mart_mn_lead_lag` | All four Curated tables from step 2 | The view and table use `CREATE OR REPLACE`, so Serving is rebuilt from Curated each run |
| 5 | [06-serving-check.sql](../sql/06-serving-check.sql) | Recalculates the TN, NE and OK correlations straight from Raw (Q3) and traces Minnesota's 2022 `rel_yoy_chg` from Raw to Serving (Q4) | `ccr_raw.nass_cattle_jan1` from step 1 and Serving from step 4 | Read-only; changes nothing. Run each query separately. |
| 6 | [07-change-test.sql](../sql/07-change-test.sql) | P3 same-input rerun comparison, changed-input test and restore | Steps 1–4 | Creates `ccr_serving.p3_baseline_mart`, `ccr_serving.p3_baseline_view` and the test copy `ccr_raw.nass_cattle_jan1_test`. The two UPDATEs change **only the test copy**, never `ccr_raw.nass_cattle_jan1`. During the test, 03 and 04 are pointed at the test copy, then pointed back afterward. |

**Comparing a rerun with this build:** the expected and observed values are in the run-results tables in sections 1–3 (Raw 10,143; dimensions 51 / 2 / 103; fact 10,143; both checks pass). A different Raw count or `MAX(load_time)` means the source changed before anything else is compared.

### Results to save before a rerun
- Steps 1 and 2 replace their tables, so this build's `extracted_at` (2026-11-20 19:22:28 UTC) and row counts are overwritten on the next run. They are recorded above, and screenshots of each verification and check output are saved.
- P3's same-input rerun and changed-input demonstrations compare against these saved results.

### Main limitation of this P2 path
- **No version history yet.** Raw and Curated are both replaced on each run, and every fact row is `is_current = TRUE`. If NASS revised an estimate, a rerun would overwrite the old value instead of keeping it as a retired version. The P1 history plan (keep versions with `source_load_ts` and `is_current`) is designed but not yet implemented.
- The source itself ends at Jan 1, 2022 and is annual, so leads are measured in whole years.

### Next P3 build step
Build `ccr_serving.v_state_inventory_annual` from the Curated fact: beef cows, heifers, the heifer ratio (NULL when either is missing), the year-over-year change using consecutive years only, and the change relative to the U.S. Then build `ccr_serving.mart_mn_lead_lag` and confirm it reproduces the P1 result (TN 2 yrs, NE 2 yrs, OK 3 yrs).

### Update from P1 feedback: history test
P1's planned test said a −3% revision to Minnesota's **2021** beef cows would recalculate the **2022** heifer ratio. That was incorrect: the ratio uses same-year counts. The revised P3 test:
1. Only one current row remains for Minnesota's 2021 beef cow key.
2. Minnesota's **2021** heifer ratio and its **2021 and 2022** year-over-year changes are recalculated, with before and after values recorded.
3. The lead-lag correlations are recalculated and the **size of the change is reported**, rather than held to a fixed threshold.

The model ([model.md](model.md)) is unchanged by this build: the tables and columns match the P1 design, with the `ccr_` dataset names noted in section 1.

### AI and tool use
- I used Claude to draft 02-ingest.sql, 03-curate.sql and 04-acceptance.sql, and to help structure this MD file
  - Every query was run by myself in BigQuery after checking the bytes estimate.
  - Compared each result with independent numbers from P1: Raw rows 10,143 = P1 Query 2; per-series counts 5,126 / 5,017 = P1 Query 4; U.S. = sum of states 103 / 103 = P1 Query 6.
  - Confirmed the geography list (51 rows, national row FIPS 99) before building `dim_state`, which led to sorting FIPS codes numerically.
  - Traced one value (Minnesota beef cows, 2022: "360,000" → 360000) through every layer.

# P3 Build

## Part 1: Build a Serving output
- **Intended users:** Minnesota cow-calf producers
- **Question answered:** Which states' beef cow herd changes run 1–3 years ahead of Minnesota's?
- **Serving output:** `ccr_serving.mart_mn_lead_lag`
- **One row represents:** one leader state and one lead of k years (k = 0–3). The row holds the correlation between that state's beef cow change relative to the U.S. in year *t* and Minnesota's in year *t + k*, for all years, up to 1990, and after 1990. k = 0 is the same-year baseline, not a lead.
- [05-serve.sql](../sql/05-serve.sql) creates:
  - `ccr_serving` dataset
  - `ccr_serving.v_state_inventory_annual` (view): one row per state or national level and year, with beef cows, heifers, `heifer_ratio`, `yoy_chg`, the U.S. change that year (`us_yoy_chg`) and `rel_yoy_chg` (state change minus U.S. change). It reads the current Curated rows (`is_current = TRUE`).
  - `ccr_serving.mart_mn_lead_lag` (table): built from the view. It uses the same logic as [P1 Query 8](../sql/01_source_profile.sql), so the two results can be compared directly.

### Rules carried from P1 into Serving
- **Consecutive years only:** `yoy_chg` is NULL when the prior beef cow year is missing, so no change spans a gap.
- **National trend removed:** `rel_yoy_chg = yoy_chg − us_yoy_chg`, using the published U.S. row. Check 2 shows it equals the sum of the states.
- **Missing heifers:** `heifer_ratio` is NULL when either count is missing, never 0.
- **Minimum history:** a state and lead are kept only if `n_years >= 30`.
- **Rounding:** correlations are rounded to 4 decimals, not P1's 2, so the small shifts in Part 3 stay visible and reruns compare exactly.
- **Labels:** every row carries `data_as_of = 'As of Jan 1, 2022'` and `signal_note = 'Candidate signal, not a forecast'`. These two columns were added to the P1 model for the Risk label check.

### Reading the output
- **Candidate leader rule:** k = 1–3, with `r_early_to_1990 >= 0.2` and `r_late_after_1990 >= 0.2`.
- **`n_years`** counts Minnesota years matched, as P1 did. For complete states, the first leader year (1920) has no prior year, so CORR uses `n_years − 1` pairs.
- **The signals are weak:** r ≈ 0.2 explains about 5% of the variation in Minnesota's later change. They are states to watch, not forecasts.

### [05-serve.sql](../sql/05-serve.sql) Run Results

| Check | Expected | Observed |
|---|---|---|
| Mart rows | 196 (49 states × 4 leads), if every state has ≥ 30 years | 196 |
| Rows per lead (k = 0/1/2/3) | 49 each | 49 / 49 / 49 / 49 |
| Candidate leaders (k = 1–3, early and late ≥ 0.2) | TN k=2, NE k=2, OK k=3 (P1 Query 8) | TN k=2, OK k=3 |
| TN, k = 2 (early / late) | 0.36 / 0.21 (P1, 2 dp) | 0.3618 / 0.2130 |
| OK, k = 3 (early / late) | 0.24 / 0.22 | 0.2374 / 0.2163 |
| NE, k = 2 (early / late) | 0.20 / 0.23 | 0.1976 / 0.2330 |

**Nebraska difference:** P1 rounded correlations to 2 decimals, so Nebraska's early value (0.1976) displayed as 0.20 and was counted as passing. The mart keeps 4 decimals and applies the 0.2 threshold to the unrounded value, so Nebraska falls just short. The threshold is unchanged: Nebraska is reported as a **near-miss**, and the candidate leaders are Tennessee (2 years ahead) and Oklahoma (3 years ahead).

## Part 2: Check one number

**Number checked:** Tennessee, lead 2 years, `r_early_to_1990` in `ccr_serving.mart_mn_lead_lag`. It is the strongest candidate signal and the main answer to the question.

**Independent query:** Q3 in [06-serving-check.sql](../sql/06-serving-check.sql) recalculates the correlations straight from `ccr_raw.nass_cattle_jan1` using the P1 Query 8 logic. It does not read Curated or Serving.

| State, lead | Measure | Expected (Raw query) | Observed (mart) |
|---|---|---|---|
| **TN, 2** | **`r_early_to_1990`** | **0.3618** | **0.3618** |
| TN, 2 | `r_all` / late / `n_years` | 0.3264 / 0.2130 / 101 | 0.3264 / 0.2130 / 101 |
| OK, 3 | `r_all` / early / late | 0.2322 / 0.2374 / 0.2163 | 0.2322 / 0.2374 / 0.2163 |
| NE, 2 | `r_all` / early / late | 0.1998 / 0.1976 / 0.2330 | 0.1998 / 0.1976 / 0.2330 |

**What the comparison checks:** that the Curated type conversion, the dimension-key joins, the Serving pivot, the consecutive-year rule, the U.S. subtraction and the year *t* to *t + k* join together give the same result as a direct calculation from Raw.

**Unexpected difference:** P1 listed Nebraska as a third leader (0.20 / 0.23). The mart does not. Both the Raw query and the mart give Nebraska's early value as 0.1976. It displayed as 0.20 in P1 because P1 rounded to 2 decimals before the 0.2 rule was applied. The pipeline seems to be working properly, so with the rule staying at 0.2 on unrounded values, Nebraska is reported as a near-miss.

### Explanation extended to Serving
`rel_yoy_chg` in `v_state_inventory_annual` is the year-over-year % change in Curated `head_count`, for rows where class = Beef cows and `is_current = TRUE`. It is NULL unless the prior `dim_date.year` is exactly one year earlier. The published U.S. row's change for the same year is then subtracted. `mart_mn_lead_lag` correlates each state's `rel_yoy_chg` in year *t* with Minnesota's in year *t + k*.

**Checked for Minnesota 2022** (Q4 in [06-serving-check.sql](../sql/06-serving-check.sql)):

| Input (Raw) | Value |
|---|---|
| MN beef cows 2021 → 2022 | 335,000 → 360,000 (+7.46%) |
| U.S. beef cows 2021 → 2022 | 30,843,600 → 30,125,100 (−2.33%) |
| **Expected `rel_yoy_chg`** | 0.0746 − (−0.0233) = **0.0979** |
| **Observed `rel_yoy_chg`** | **0.0979** |
| Serving | `rel_yoy_chg` in `v_state_inventory_annual` (MN % change − U.S. % change) | 0.0979 |
| Serving | `mart_mn_lead_lag`: Minnesota's `rel_yoy_chg` correlated with each state's, k years earlier | TN k=2 early 0.3618 |
| Audience output | Candidate leader states for Minnesota producers | TN (2 yrs), OK (3 yrs) |


## Part 3: Change one number and trace it
Queries: [07-change-test.sql](../sql/07-change-test.sql)

### Same-input rerun
Before rerunning, the mart and view were saved to `ccr_serving.p3_baseline_mart` and `p3_baseline_view`. The full pipeline was then rerun with the same input (02 → 03 → 04 → 05).

| Check | Expected | Observed |
|---|---|---|
| Raw rows / newest `load_time` | 10,143 / 2022-01-31 15:05:53 | 10,143 / 2022-01-31 15:05:53 |
| `extracted_at` | New timestamp (by design) | Dec 2, 2026, 9:39:00 PM UTC-6 |
| Acceptance checks 1 and 2 | Pass | Pass |
| Mart rows (baseline / rerun) | 196 / 196 | 196 / 196 |
| Mart rows with any changed value | 0 | 0 |

**Result:** the final Serving rows and values match. Only `extracted_at` changed.

### Same-input rerun
Before rerunning, the mart and view were saved to `ccr_serving.p3_baseline_mart` and `p3_baseline_view`. The full pipeline was then rerun with the same input (02 → 03 → 04 → 05). After each run, the mart's `last_modified` was checked to confirm 05 had rebuilt it.

**Result:** the final Serving rows and values match. Only `extracted_at` changed, which is expected because 02 records when each copy is made.

### Changed-input test
**Value changed:** Minnesota beef cows, Jan 1 2021. Original Raw `value` `'335,000'` changed to `'324,950'` (−3%) in the test copy `ccr_raw.nass_cattle_jan1_test`, matching the revised P1 history test.

**Steps rerun:** 03-curate.sql (all four Raw references pointed at the test copy) → 04-acceptance.sql (Check 1's Raw reference pointed at the test copy) → 05-serve.sql. 02-ingest.sql was not rerun, because it is the step that loads Raw.

**Predicted before the change:** only Minnesota 2021 and 2022 change in the view. In the mart, `r_early_to_1990` and `n_years` stay the same (both changed years are after 1990), and `r_all` and `r_late_after_1990` shift.

**Curated**
| Field | Before | After |
|---|---|---|
| MN beef cows 2021 `head_count` | 335,000 | 324,950 |
| Check 2 (U.S. = sum of states), beef cows | 103 / 103 match | 102 / 103, max difference 10,050 |

Check 2 fails on purpose - one state changed and the published U.S. total did not. Check 1 still passes, because Raw and Curated agree.

**Serving view (`v_state_inventory_annual`):** only two rows changed, both Minnesota.
| MN year | Field | Before | After |
|---|---|---|---|
| 2021 | `beef_cows` | 335,000 | 324,950 |
| 2021 | `heifer_ratio` | 0.2388 | 0.2462 |
| 2021 | `yoy_chg` | −0.0822 | −0.1097 |
| 2021 | `rel_yoy_chg` | −0.0664 | −0.0939 |
| 2022 | `yoy_chg` | 0.0746 | 0.1079 |
| 2022 | `rel_yoy_chg` | 0.0979 | 0.1312 |

The 2022 `heifer_ratio` did not change, because it uses same-year counts (the P1 correction noted in P2).

**Serving mart (`mart_mn_lead_lag`)**
| Measure | Result |
|---|---|
| Rows changed | 196 of 196 (Minnesota is the reference series in every row) |
| Largest change in `r_early_to_1990` / `n_years` | 0 / 0 |
| Largest change in `r_all` | 0.0182 (AK, k = 3); 14 rows changed by ≥ 0.01 |
| Largest change in `r_late_after_1990` | 0.0702 (SD, k = 0) |

| Candidate leader | `r_all` | Late (after 1990) | Still passes |
|---|---|---|---|
| TN, k = 2 | 0.3264 → 0.3216 | 0.2130 → 0.2019 | Yes |
| OK, k = 3 | 0.2322 → 0.2321 | 0.2163 → 0.2166 | Yes |
| NE, k = 2 (near-miss) | 0.1998 → 0.1957 | 0.2330 → 0.2089 | No (early 0.1976) |

Candidate leaders after the change (k = 1–3, early and late ≥ 0.2): TN k=2, OK k=3, from the Q1 rerun

**Interpretation:** the leader list did not change, as P1 predicted. But P1's bound of "less than 0.01" would have failed for 14 of 196 rows, which supports the P2 decision to report the size of the change instead. The late-period correlations are the most sensitive, because they rest on about 30 years. Tennessee's late value is now only 0.0019 above the 0.2 threshold, so a single revision could move a state on or off the list. This is why the output is labeled "candidate signal, not a forecast."

### Restore
The test copy was set back to `'335,000'` (1 row modified, confirmed by reading the stored value), and 03 → 04 → 05 were rerun

| Check | Expected | Observed |
|---|---|---|
| Mart vs baseline: changed rows | 0 | 0 |
| View vs baseline: changed rows | 0 | 0 |
| Check 2, beef cows | 103 / 103 | 103 / 103 |

Afterward, 03 and 04 were pointed back at `ccr_raw.nass_cattle_jan1`

### AI and tool use (P3)
- I used Claude to draft 05-serve.sql, 06-serving-check.sql, 07-change-test.sql and the structure of the markdown file.
- I ran every query myself in BigQuery after checking the bytes estimate.
- I checked the Serving results against an independent recalculation from Raw (Q3), a hand calculation for Minnesota 2022 (Q4), and P1 Query 8.
