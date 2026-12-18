 # A Cattle Cycle Review
U.S. and Minnesota beef cattle inventory, 1920–2022 (USDA NASS data as of Jan 1, 2022)
---
**Author:** Adam Taylor  ·  **Course:** SEIS 732 Data Warehousing  ·  **Status:** P4 – Finished Product
---

## Purpose
This repository contains the **P4 finished product**: a two-page Power BI report for Minnesota cow-calf producers, built on the BigQuery pipeline from P0–P3. It shows which states' beef cow herds have moved 1–3 years ahead of Minnesota's, and how closely those moves have shown up in Minnesota. Start with the report below, then [docs/p4-product.md](docs/p4-product.md) for how to read it, where the numbers come from and how to refresh them.

## The Cattle Cycle
Beef cattle numbers rise and fall in a cycle of roughly 8–12 years:
- When prices are high, ranchers keep young female cattle (heifers) to grow their herds.
- A heifer takes about 2 years to produce a calf, and that calf takes another 1–2 years to reach market. So extra supply arrives years later, and prices drop.
- When prices are low, ranchers sell off cows and the herd shrinks. That eventually tightens supply, prices rise again, and the cycle repeats.
---
## P4 product

**[Open the report in Power BI](https://app.powerbi.com/groups/me/reports/a582179d-7332-4ac1-ae82-f780ffe07d4a)** · Data as of Jan 1, 2022 · Report last refreshed December 17th, 2026
- **Page 1** maps which states' beef cow herds have moved 1–3 years ahead of Minnesota's. Current candidate leaders: **Oklahoma** (3 years ahead) and **Tennessee** (2 years ahead).
- **Page 2** lines up Minnesota's herd changes with a chosen leader state's, shifted by its lead, and shows Minnesota's heifer ratio.

The signals are weak (r ≈ 0.2). They point to states worth watching, **not a forecast**.

### Screenshots
If you can't open the Power BI link, the screenshots below show both pages. Click an image to open the live report.

**Page 1: Which states' herds move ahead of Minnesota's?**
[![Page 1: map of each state's signal and lead compared to Minnesota](powerbi/page1.png)](https://app.powerbi.com/groups/me/reports/a582179d-7332-4ac1-ae82-f780ffe07d4a)

**Page 2: Do the leaders' moves show up in Minnesota?** (Tennessee selected)
[![Page 2: Minnesota vs. Tennessee shifted 2 years, and Minnesota heifer ratio](powerbi/page2.png)](https://app.powerbi.com/groups/me/reports/a582179d-7332-4ac1-ae82-f780ffe07d4a)

## P4 files

| File | What it contains |
|---|---|
| [docs/p4-product.md](docs/p4-product.md) | Audience and question, how to read each page, two results traced to their source, refresh steps, caveats, AI use |
| [powerbi/powerbi-measures.dax](powerbi/powerbi-measures.dax) | Every DAX measure and table in the report |
| [powerbi/page1.png](powerbi/page1.png), [powerbi/page2.png](powerbi/page2.png) | Screenshots of both report pages |

## P3 files

| File | What it contains |
|---|---|
| [docs/p2-build.md](docs/p2-build.md) | P3 section: Serving output, number check, same-input rerun and changed-input trace |
| [sql/05-serve.sql](sql/05-serve.sql) | Curated → Serving: `v_state_inventory_annual` and `mart_mn_lead_lag` |
| [sql/06-serving-check.sql](sql/06-serving-check.sql) | Independent recalculation of Serving numbers from Raw |
| [sql/07-change-test.sql](sql/07-change-test.sql) | Rerun comparison, changed-input test and restore |

## P2 files

| File | What it contains |
|---|---|
| [docs/p2-build.md](docs/p2-build.md) | Build explanation, run order, check results, and field trace |
| [sql/02-ingest.sql](sql/02-ingest.sql) | Source-to-Raw step, when SQL performs that step |
| [sql/03-curate.sql](sql/03-curate.sql) | Curated transformations |
| [sql/04-acceptance.sql](sql/04-acceptance.sql) | Executable checks |

## P1 files

| File | What it contains |
|---|---|
| [docs/p1_plan.md](docs/p1_plan.md) | Question, source check and grain test, model and history plan, build plan with checks, change memo |
| [docs/model.md](docs/model.md) | Planned dimensional model of the data warehouse using Mermaid |
| [sql/01_source_profile.sql](sql/01_source_profile.sql) | Reproducible grain, coverage, revision, lead-lag and price-series queries (1–13) |

## P0 files

| File | What it contains |
|---|---|
| [docs/p0-feasibility.md](docs/p0-feasibility.md) | Audience, questions, source, profile, need-to-source fit, risks, first P1 decision, AI/tool use |
| [sql/00_feasibility.sql](sql/00_feasibility.sql) | Reproducible schema, row-count, coverage and data-quality queries |
| [evidence/p0-feasibility-results.md](evidence/p0-feasibility-results.md) | Summarized results of those queries (counts, ranges, constraints only, no source rows) |

## Audience
Minnesota **ranchers/cow-calf producers** who are looking for insight into the cattle cycle to make herd expansion or reduction decisions. The product tracks beef cow inventory across U.S. states using USDA NASS data in BigQuery.

## Need
Each fall and winter, ranchers ask, “Should I hold on to heifers to grow my herd, or sell them?” Evidence about where Minnesota is at in the cycle compared to other states across the US could support better decision making.

## Data source

- **Dataset:** USDA National Agricultural Statistics Service (NASS) Quick Stats
- **BigQuery location:** `bigquery-public-data.usda_nass_agriculture`
- **Primary table:** `animals_products` (filtered to `commodity_desc = 'CATTLE'`)
- **Other candidate tables:** None for now. Census tables may later be considered to analyze county-level data
- **Coverage observed:** state inventory 1867–2022; prices received 1909–2022; county inventory 1920–2022 (see evidence file for details)
- **Region:** US
- **Refresh:** Static snapshot; dataset description reads "Data Updated On: 2023-03-18".
- **Links:** https://console.cloud.google.com/bigquery?p=bigquery-public-data&d=usda_nass_agriculture&page=dataset · https://quickstats.nass.usda.gov/ · https://quickstats.nass.usda.gov/src/glossary.pdf
- **Use and attribution:** Source data are USDA NASS Quick Stats, listed on Data.gov as public under a [Creative Commons CC0](http://creativecommons.org/publicdomain/zero/1.0/) license ([Data.gov entry](https://catalog.data.gov/dataset/quick-stats-agricultural-database-api)). Accessed through Google Cloud's BigQuery public datasets. Credit: *USDA National Agricultural Statistics Service, Quick Stats.*

## Refreshing the product
Run [02-ingest.sql](sql/02-ingest.sql) → [03-curate.sql](sql/03-curate.sql) → [04-acceptance.sql](sql/04-acceptance.sql) → [05-serve.sql](sql/05-serve.sql) in BigQuery (location US), then refresh the dataset in Power BI. Full steps and checks are in the "Freshness and refresh" section of [docs/p4-product.md](docs/p4-product.md).

## Reproducing the P0 checks

1. Open the [BigQuery console](https://console.cloud.google.com/bigquery) in the course Google Cloud project.
2. Open `sql/00_feasibility.sql` and run each query separately. **Check the estimated bytes processed** before running.
3. Compare the output with `evidence/p0-feasibility-results.md`.

No credentials, service-account keys or local data files are needed or stored in this repository.

## Repository structure

```
README.md
.gitignore
docs/
  p0-feasibility.md
  p1_plan.md
  p2-build.md
  p4-product.md
  model.md
evidence/
  p0-feasibility-results.md
powerbi/
  powerbi-measures.dax
  page1.png
  page2.png
sql/
  00_feasibility.sql
  01_source_profile.sql
  02-ingest.sql
  03-curate.sql
  04-acceptance.sql
  05-serve.sql
  06-serving-check.sql
  07-change-test.sql
```

## Data handling

- This repository contains **SQL, DAX, screenshots and summarized results only**. It holds no source rows, extracts, downloads or Power BI data files.
- Secrets, credentials and data files are excluded in [.gitignore](.gitignore).

## Milestones

| Milestone | Tag / commit | Notes |
|---|---|---|
| P0 – Need, audience, dataset & feasibility | p0-submission | complete 10/14 |
| P1 - Grain, Model, History & Pipeline Plan | p1-submission | complete 10/28 |
| P2 - Working Ingestion, Curation & Acceptance Checks| p2-submission | complete 11/20 |
| P3 - Serving Output, Check & Change Trace | p3-submission | complete 12/2 |
| P4 - Finished Product | p4-submission | complete 12/17 |
