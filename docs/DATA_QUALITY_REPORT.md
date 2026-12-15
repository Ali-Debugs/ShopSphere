# Data Quality Report

Seed used: `101` — local candidate profiling output from `scripts/profile_data.py`. No production transformations have run yet.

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
| # | Issue | Table / column | Rows affected | Handling (fix / quarantine / keep) — planned | Check name (proposed) |
|---|---|---|---|---|---|
| 1 | Exact duplicates | Orders / items | 133 / 212 initial; 8 / 12 incremental | Keep raw; deduplicate staging | order_line_unique |
| 2 | Repeated customer IDs | Customers | 15 excess initial records | Normalize email casing; deduplicate equivalent records, investigate remaining conflicts | customer_version_unique |
| 3 | Missing/blank contact data and unknown consent | Customers | Email 78/11; blank phone 273/19; consent 835/90 | Normalize blanks to NULL; keep optional nulls | required_keys_not_null |
| 4 | Country, category, channel, status, currency, boolean variants | Customers/products/orders | 18 country variants per batch; other counts available in profiling output | Canonical mappings and typed staging | accepted_values |
| 5 | Currency-symbol prices | Products/list_price | 3/0 | Parse numeric values | price_range |
| 6 | Negative quantities | Items | 98/8 raw rows | Quarantine | quantity_range |
| 7 | Unknown customer/product/order references | Orders/items | 55/9 orders; 99/2 product references; 0/0 missing order references (deduplicated) | Quarantine and exclude dependent lines; retain rejection reasons | fact_referential_integrity |
| 8 | Future orders | Orders/order_ts | 33/1 unique orders | Quarantine when event > source ingestion | event_time_valid |
| 9 | Pre-signup orders | Orders/customers | 4987/39 unique orders; 15 batch_02 orders for new customers | Extend initial snapshot validity; enforce signup for new customers; retain anomaly evidence | customer_temporal_integrity |
| 10 | Former orphan keys appear later | Orders/customers | 55 match later, all 55 predate signup | Keep quarantined after temporal revalidation | orphan_recovery_valid |
| 11 | Mixed date formats | Orders/order_ts | 0 unparseable in both batches with explicit parser | Parse using format-specific rules | order_date_valid |
| 12 | Missing optional payment/discount attributes | Orders | Payment 313/19; discount code 8200/503 | Keep missing payment; treat empty code as no code | accepted_values |

Counts may overlap and use different grains. Negative prices and invalid discounts: zero detected in both batches. Do not sum issue counts as total quarantine.

### Incremental observations
- 120 existing customers received, 150 new; 83 segment changes. Actual address change count and SCD2 versions still to verify.
- 25 existing product IDs received; zero observed unit cost changes.
- 80 existing order IDs received; 960 new IDs, of which 60 have historical dates. No conflicting timestamp ties within batch_02; cross-batch tie verification pending.

### Exploratory financial impact
| Measure | batch_01 | batch_02 |
|---|---:|---:|
| Otherwise eligible delivered-order revenue | 9,793,096.18 | 580,488.68 |
| Pre-signup revenue | 3,122,112.26 | 4,289.59 |
| Share affected | 31.88% | 0.74% |

USD; excludes selected invalid lines/headers. Batch_02 calculation is limited to incoming items and headers, not cumulative status-updated mart revenue. These estimates support the approved initial-history exception, not final business KPIs.

## 3. Automated checks
| Check | Type | Severity (critical / warning) | Result batch_01 | Result batch_02 |
|---|---|---|---|---|
| required_keys_not_null | Not null | Critical | Pending | Pending |
| order_line_unique | Unique | Critical | Pending | Pending |
| fact_referential_integrity | Relationships | Critical | Pending | Pending |
| accepted_values | Accepted values | Critical | Pending | Pending |
| quantity_price_discount_range | Range | Critical | Pending | Pending |
| batch_freshness | Expected batch loaded | Critical | Pending | Pending |
| raw_to_mart_reconciliation | Reconciliation | Critical | Pending | Pending |
| customer_version_integrity | SCD2 current/overlap | Critical | Pending | Pending |

## 4. Reconciliation
| Measure | Raw | Staging | Mart | Rejected | Explained? |
|---|---|---|---|---|---|
| Order lines | 32,044 / 1,874 per batch | Pending | Pending | Pending | Pending |
| Net revenue | Not yet reconciled | Pending | Pending | Pending | Pending |

### 4.1 Raw Ingestion Reconciliation

- Batch_01: 50,912 records ingested.
- Batch_02: 3,217 records ingested.
- Total: 54,129 records preserved.
- Both batch replays resulted in zero additional inserts.
- Database counts matched source profiling counts.
- All 16 file-level execution steps completed successfully.
- No records rejected during raw ingestion.
- Business-level validation is deferred to staging.