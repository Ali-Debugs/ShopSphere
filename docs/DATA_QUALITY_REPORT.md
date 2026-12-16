# Data Quality Report

Seed used: `101` — local candidate profiling output from `scripts/profile_data.py`. Results below combine initial profiling with verified final seed-101 execution.

## 1. Profiling summary (raw)
| File | Rows | Distinct keys | Duplicates | Notes |
|---|---:|---:|---:|---|
| batch_01/customers.json | 2515 | 2500 | 0 | 15 excess business-key records; 78 null emails; 835 null opt-ins |
| batch_01/products.csv | 220 | 220 | 0 | 3 list prices with $ |
| batch_01/orders.csv | 16133 | 16000 | 133 | 313 missing payment methods; 8200 empty discount codes |
| batch_01/order_items.csv | 32044 | 31832 | 212 | 98 raw negative quantities |
| batch_02/customers.json | 270 | 270 | 0 | 11 null emails; 90 null opt-ins |
| batch_02/products.csv | 25 | 25 | 0 | List prices inferred as numeric |
| batch_02/orders.csv | 1048 | 1040 | 8 | 19 missing payment methods; 503 empty discount codes |
| batch_02/order_items.csv | 1874 | 1862 | 12 | 8 raw negative quantities |

Duplicates column counts exact duplicates. Total raw rows: 54,129. Counts are per source file, not final mart totals.

## 2. Issues found and how they were handled
| #  |  Issue  |  Table / column  |  Rows affected  |  Handling (fix / quarantine / keep) |
| --- | --- | --- | --- | --- |
| 1  |  Exact duplicates  |  Orders / items  |  133 / 212 initial; 8 / 12 incremental  |  Keep raw; deduplicate staging |
| 2  |  Repeated customer IDs  |  Customers  |  15 excess initial records  |  Normalize email casing; deduplicate equivalent records, investigate remaining conflicts |
| 3  |  Missing/blank contact data and unknown consent  |  Customers  |  Email 78/11; blank phone 273/19; consent 835/90  |  Normalize blanks to NULL; keep optional nulls |
| 4  |  Country, category, channel, status, currency, boolean variants  |  Customers/products/orders  |  18 country variants per batch; other counts available in profiling output  |  Canonical mappings and typed staging |
| 5  |  Currency-symbol prices  |  Products/list_price  |  3/0  |  Parse numeric values |
| 6  |  Negative quantities  |  Items  |  98/8 raw rows  |  Quarantine |
| 7  |  Unknown customer/product/order references  |  Orders/items  |  55/9 orders; 99/2 product references; 0/0 missing order references (deduplicated)  |  Quarantine and exclude dependent lines; retain rejection reasons |
| 8  |  Future orders  |  Orders/order_ts  |  33/1 unique orders  |  Quarantine when event > source ingestion |
| 9  |  Pre-signup orders  |  Orders/customers  |  4987/39 unique orders; 15 batch_02 orders for new customers  |  Extend initial snapshot validity; enforce signup for new customers; retain anomaly evidence |
| 10  |  Former orphan keys appear later  |  Orders/customers  |  55 match later, all 55 predate signup  |  Keep quarantined after temporal revalidation |
| 11  |  Mixed date formats  |  Orders/order_ts  |  0 unparseable in both batches with explicit parser  |  Parse using format-specific rules |
| 12  |  Missing optional payment/discount attributes  |  Orders  |  Payment 313/19; discount code 8200/503  |  Keep missing payment; treat empty code as no code |

Counts may overlap and use different grains. Negative prices and invalid discounts: zero detected in both batches. Do not sum issue counts as total quarantine.

### Incremental observations
- 120 existing customers received, 150 new; 83 segment changes. Final mart contains 120 historical versions and 83 segment transitions; address-only count not separately reported.
- 25 existing product IDs received; zero observed unit cost changes.
- 80 existing order IDs received; 960 new IDs, of which 60 have historical dates. No conflicting timestamp ties within batch_02; conflicting latest timestamps are handled conservatively by validation.

### Exploratory financial impact
| Measure | batch_01 | batch_02 |
|---|---:|---:|
| Otherwise eligible delivered-order revenue | 9,793,096.18 | 580,488.68 |
| Pre-signup revenue | 3,122,112.26 | 4,289.59 |
| Share affected | 31.88% | 0.74% |

USD; excludes selected invalid lines/headers. Batch_02 calculation is limited to incoming items and headers, not cumulative status-updated mart revenue. These estimates support the approved initial-history exception, not final business KPIs.

## 3. Final reconciliation

| Entity | Batch 01 raw | Batch 02 raw | Batch 01 staging | Batch 02 staging | Removed | Latest accepted / mart |
|---|---:|---:|---:|---:|---:|---:|
| Customers | 2,515 | 270 | 2,500 | 270 | 15 | 2,770 versions (2,650 customers) |
| Products | 220 | 25 | 220 | 25 | 0 | 220 |
| Orders | 16,133 | 1,048 | 16,000 | 1,040 | 141 | 16,847 headers |
| Order items | 32,044 | 1,874 | 31,832 | 1,862 | 224 | 33,273 fact lines |
| **Total observations** | **50,912** | **3,217** | **50,552** | **3,197** | **380** | Not additive across mart grains |

All 54,129 raw observations preserved. Staging contains 53,749 normalized observations. There were no raw ingestion rejections; 16 file-level steps across original loads and replays succeeded; both replays inserted zero raw rows. No unparseable order/ingestion timestamps or invalid numeric unit prices were observed. Five canonical countries remain.

| Reconciliation | Count |
|---|---:|
| Distinct latest order headers (17,040 staging observations − 80 repeated order IDs) | 16,960 |
| Current rejected orders | 113 |
| Accepted order headers | 16,847 |
| Accepted distinct orders represented in facts | 16,804 |
| Accepted headers whose associated lines were all rejected | 43 |
| Staged line observations | 33,694 |
| Current rejected lines | 421 |
| Accepted fact lines | 33,273 |
| Current quarantine entries | 534 |
| Historical arrival evidence | 192 |
| Total quarantine entries | 726 |

Current rejected orders: 34 future dates, 70 before customer validity, 9 unknown/invalid customers. Rejected lines: 104 invalid quantities, 101 unknown/invalid products, 217 associated with rejected orders (reason counts overlap; 421 unique lines). The 55 former orphan orders remain rejected because they precede signup. Historical arrival evidence is not an additional count of current rejected rows.

## 4. Automated checks

Source: [01_checks.sql](../sql/quality/01_checks.sql).

| Check name | Severity |
|---|---|
| `raw_staging_reconciliation` | Critical |
| `staging_duplicates` | Critical |
| `line_disposition` | Critical |
| `fact_identities` | Critical |
| `fact_keys` | Critical |
| `current_customers` | Critical |
| `customer_intervals` | Critical |
| `customer_attribution` | Critical |
| `product_date_attribution` | Critical |
| `financial_formulas` | Critical |
| `recognition` | Critical |
| `latest_header_and_lineage` | Critical |
| `accepted_categories` | Critical |
| `numeric_ranges` | Critical |
| `source_freshness` | Critical |
| `headers_without_facts` | Informational |
| `headers_without_source_lines` | Informational |
| `headers_all_lines_rejected` | Informational |
| `unexplained_headers` | Critical |

Both batches and both replays passed the 16 critical and 3 informational checks in the isolated transition run. Results are stored in `audit.quality_results`, with execution records in `audit.pipeline_runs`.

## 5. Isolated tests and transition verification

Ten PostgreSQL-backed pytest tests passed according to the candidate's execution and repository review (see `tests/test_transformations.py`). They cover date parsing, country normalization, deduplication, null-safe SCD2 changes, validity boundaries, latest headers with original lines, recognition, missing-header evidence, and rollback/persisted evidence.

| Scenario | Verified result |
|---|---|
| Clean batch_01 → batch_02 | Both successful; baseline surrogate keys stable |
| Customer SCD2 | 2,650 current + 120 historical = 2,770; 83 segment transitions; zero continuity/attribution errors |
| Status updates | 80 updated headers, 79 represented in facts, 157 original lines retained, zero stale lines |
| Late orders | 60 historical orders; 97 accepted late lines; zero missing/incorrect date attribution |
| Header coverage | All 43 absent headers had all lines rejected; zero unexplained exclusions |
| Replay batch_02 and batch_01 | Zero new raw rows; identical mart and quarantine fingerprints and financial totals |
| Controlled failure | 3,688 cancelled-line recognition violations; exit 1; 10 passed, 1 failed, 8 skipped persisted (19 total) |
| Rollback | Zero leaked invalid rows; previously committed business state unchanged |

The failure injection was temporary and run against `shopsphere_transition`, not committed production logic.

## 6. Financial reconciliation and analytical results

| Measure | Verified value |
|---|---:|
| All-status net transaction value | $18,489,315.40 |
| Delivered orders | 9,417 |
| Recognized revenue | $10,395,365.58 |
| Recognized margin | $2,773,849.34 |
| Weighted gross margin | 26.68% |
| Delivered AOV | $1,103.89 |
| Returned value | $2,026,521.30 |

Fact verification reported zero missing/unexpected line identities, invalid dimensional attribution, financial formula or lineage discrepancies. All ten analytical queries executed successfully in the transition database with zero reported duplicate/calculation errors. Q01: 25 months; Q02: 30 ranked products in six categories; Q03: 15 country/channel groups; Q04: 150 follow-ups (27 incomplete, one observed zero); Q05: 2,452 buyers across 116 score combinations; Q06: 89.56% repeat, 136.98 days average gap; Q07: returned value reconciled; Q08: four discount groups; Q09: 46 category/brand groups, none flagged below 15%; Q10: 83 changed customers across six transitions, $317,528.54 old and $6,100.05 new revenue, reconciling before rounding to $323,628.59. See [Insights](INSIGHTS.md) for interpretation.

Dashboard executive KPIs and Channel selection totals were reconciled; Category filter verification was candidate-confirmed. January 2026 is partial coverage; incomplete cohort periods are blank. Final evidence verification compared all ten saved Metabase SQL questions to the documented definitions (10/10 match), confirmed filter mappings and four tracked PNG/PDF artifacts, and confirmed all 67 mart columns against live metadata. Evidence is from local candidate execution and Codex's review; earlier isolated transition and pytest results were reused rather than rerun.
