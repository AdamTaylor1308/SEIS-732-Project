# P4 Product: States' Herds That Move Ahead of Minnesota's

**Product:** Power BI report, two pages. [Open in Power BI](https://app.powerbi.com/groups/me/reports/a582179d-7332-4ac1-ae82-f780ffe07d4a) · Screenshots: [page 1](../powerbi/page1.png), [page 2](../powerbi/page2.png)
**Data as of:** Jan 1, 2022 (USDA NASS Quick Stats; source dataset last updated 2023-03-18)
**Report last refreshed:** Dec 17, 2026

## Who it's for and the question it answers
- **Audience:** Minnesota cow-calf producers deciding each fall and winter whether to keep heifers or sell them.
- **Question:** Which states' beef cow herd changes have run 1–3 years ahead of Minnesota's?
- **Current answer:** Oklahoma (3 years ahead, Signal 0.216) and Tennessee (2 years ahead, Signal 0.213) are the candidate leaders. Nebraska (2 years ahead, 0.198) just misses.

## Page 1: States' Herds That Move Ahead of MN's
- **Map and table:** each state shows its **Signal** and **Lead (years)**. Hover over a state on the map to see both. The table is sorted by Signal, highest first.
- **Signal:** how closely a state's yearly beef cow change, relative to the U.S., matches Minnesota's change 1–3 years later. It is the *weaker* of two correlations: one for years up to 1990 and one for years after 1990. So a state scores high only if the pattern held in both periods.
- **Lead:** the number of years ahead (1, 2 or 3) at which that state's Signal is strongest.
- **Colors:** dark green = candidate leader (Signal ≥ 0.2); light green = weak signal (0.1 to 0.2); grey = little or no signal (under 0.1); blue = Minnesota, the reference state.
- **Filter:** the page shows states only (`dim_state.geo_level = 'STATE'`); the U.S. row is excluded. The filter is locked.
- **Scale:** a Signal of 0.2 explains only about 4% of the variation in Minnesota's later change. These are states to watch, **not a forecast**.

## Page 2: Do the Leaders' moves show up in Minnesota?
Page 1 gives one number per state. Page 2 shows the pattern behind that number.

- **Slicer ("Choose a State"):** picks one leader state. It opens on Tennessee. Minnesota and the U.S. row are left out of the list.
- **Top chart:** two lines by year, each showing a yearly change in beef cows minus the U.S. change (`rel_yoy_chg`):
  - **Minnesota:** Minnesota's change in that year.
  - **Selected State:** the chosen state's change from *its lead* years earlier. With Tennessee (lead 2), the point at 2000 is Tennessee's 1998 change.
  - When the lines rise and fall together, the selected state moved first. The title names the state and its lead.
- **Bottom chart:** Minnesota replacement heifers per beef cow. A higher ratio means ranchers are keeping heifers to grow the herd.
- **Gaps** in the lines mark a year whose prior year is missing. The change is left blank instead of spanning the gap (the consecutive-years rule from P1).
- **Time period:** the data ends in 2022, so the page shows how well the pattern held in the past. It does not predict 2023 onward.

## Trace one result: Tennessee, Signal 0.213, Lead 2 (page 1)
1. **Report:** in the page 1 table, Tennessee shows Signal 0.213 and Lead 2. The report rounds to 3 decimals; the unrounded value is 0.2130.
2. **DAX measures** (in the Power BI model, copied in [powerbi-measures.dax](../powerbi/powerbi-measures.dax)):
   - `Signal Strength` = the smaller of `r_early_to_1990` and `r_late_after_1990`. For TN at k = 2 that is min(0.3618, 0.2130) = 0.2130.
   - `Best Signal` takes the highest `Signal Strength` across leads 1–3. Lead 0 is the same-year baseline, not a lead, so it is excluded.
   - `Best Lead` returns the lead that produced the Best Signal. If two leads tie, it returns the longer one.
3. **Serving table:** `ust-seis732.ccr_serving.mart_mn_lead_lag`, row `leader_state_alpha = 'TN'`, `lead_years = 2`. It is built by [05-serve.sql](../sql/05-serve.sql) from `v_state_inventory_annual`.
4. **Independent check:** Q3 in [06-serving-check.sql](../sql/06-serving-check.sql) recalculates TN k = 2 straight from Raw and gets the same values: 0.3618 / 0.2130 (see the P3 section of [p2-build.md](p2-build.md)).
5. **Source:** `bigquery-public-data.usda_nass_agriculture.animals_products`, beef cows Jan 1 inventory, loaded by [02-ingest.sql](../sql/02-ingest.sql) and curated by [03-curate.sql](../sql/03-curate.sql).

## Trace a second result: Minnesota 2022, 9.8% (page 2)
1. **Report:** on the top chart, the Minnesota line at 2022 reads 9.8%.
2. **DAX:** `MN Rel Change` returns `rel_yoy_chg` for `state_alpha = 'MN'` in the year on the axis.
3. **Serving view:** `ust-seis732.ccr_serving.v_state_inventory_annual`, row MN, 2022, `rel_yoy_chg = 0.0979`. It is built by [05-serve.sql](../sql/05-serve.sql).
4. **Hand check:** Q4 in [06-serving-check.sql](../sql/06-serving-check.sql). Minnesota beef cows went from 335,000 to 360,000 (+7.46%) while U.S. beef cows went from 30,843,600 to 30,125,100 (−2.33%): 0.0746 − (−0.0233) = 0.0979.
5. **Shifted line check:** the Tennessee line at 2022 shows [X.X%], which matches Tennessee's 2020 `rel_yoy_chg` of [0.0XXX] in the same view. Query:
   ```sql
   SELECT state_alpha, year, rel_yoy_chg
   FROM `ust-seis732.ccr_serving.v_state_inventory_annual`
   WHERE state_alpha IN ('MN','TN') AND year IN (2020, 2022);
   ```

## Freshness and refresh
- **Data last updated:** the NASS source ends at Jan 1, 2022. Google's public copy reads "Data Updated On: 2023-03-18". No newer data will appear unless Google refreshes the public dataset.
- **Report last refreshed:** Dec 17, 2026. The screenshots in [../powerbi/](../powerbi/) were taken the same day.
- **How to refresh:** in project `ust-seis732` (location US), run 02 → 03 → 04 → 05 in order (see the run order in [p2-build.md](p2-build.md)). Confirm that both acceptance checks pass and that Q1 in 05-serve.sql still lists the candidate leaders. Then refresh the dataset in Power BI, retake the screenshots, and update the refresh date here and in the README.
- **Power BI tables used** ([Import / DirectQuery] from BigQuery):
  - `ccr_curated.dim_state`, linked to both Serving objects on `state_key`
  - `ccr_serving.mart_mn_lead_lag` (page 1)
  - `ccr_serving.v_state_inventory_annual` (page 2)
  - `Years`: a DAX table of the view's years, not linked to the other tables, so page 2 can shift one line by a state's lead

## What to watch out for
- **Correlation, not a forecast.** The signals are weak, and a state's herd moving first does not cause Minnesota's to move.
- **Close to the line.** Tennessee's after-1990 value is 0.2130, barely above 0.2. In the P3 change test, one −3% revision to Minnesota's 2021 count lowered it to 0.2019. Nebraska misses at 0.1976.
- **Rounding matters.** The 0.2 rule is applied to unrounded values. P1 rounded to 2 decimals and counted Nebraska; the report does not.
- **Annual data only.** Leads come in whole years, and the data stops at 2022.
- **No price or county data.** The report shows herd size only. It does not show cattle prices, slaughter or local conditions.
- **No version history.** A rerun replaces old values instead of keeping NASS revisions (see "Main limitation" in p2-build.md).

## AI and tool use (P4)
- I used Claude to help write the DAX measures, plan the layout of page 2, review the report file, and format the markdown files.
- **How I checked it:**
  - Page 1: the report shows Oklahoma 0.216 (k = 3) and Tennessee 0.213 (k = 2), matching the mart values 0.2163 and 0.2130 and the independent recalculation from Raw in P3. Only Oklahoma and Tennessee are dark green, matching Q1 in 05-serve.sql, and Nebraska shows light green (0.198).
  - Page 2: Minnesota 2022 shows 9.8%, matching the P3 hand calculation (0.0979). The shifted Tennessee line at 2022 matches Tennessee's 2020 value in BigQuery. Switching the slicer to Oklahoma changes the title to "shifted 3 years".
