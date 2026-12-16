# Data Dictionary

Seed 101. Four mart tables, 67 columns. Counts describe the cumulative state after both batches; types and constraints were checked against source DDL and live database metadata. Final verification confirmed 12/11/14/30 columns (67 total), eight nullable columns (3/3/0/2), four primary keys, three foreign keys, three unique constraints, eight check constraints and eight indexes, with zero unvalidated constraints. The partial unique current-customer index was confirmed.

Source definitions: [04_dimensions.sql](../sql/ddl/04_dimensions.sql) and [05_fact_order_items.sql](../sql/ddl/05_fact_order_items.sql).

**Conventions**

- PK = primary key.
- FK = foreign key.
- UQ = unique constraint.
- All columns are `NOT NULL` unless marked nullable.
- Source business timestamps use PostgreSQL `TIMESTAMP` with the project's UTC interpretation.
- Monetary values use USD and PostgreSQL `NUMERIC`.
- Financial rounding occurs at presentation time.

## 1. `mart.dim_customer`

**Grain:** One row per distinct historical customer address or segment version.

**Strategy:** SCD Type 2.

**Population:** 2,770 versions representing 2,650 customers.

| Column | Type | Definition and source |
|---|---|---|
| `customer_key` | UUID | PK. Deterministic MD5-derived UUID from customer identity and validity start. |
| `customer_id` | BIGINT | Natural customer identifier from validated CRM observations. |
| `address_city` | TEXT | Nullable. Normalized city. SCD2 tracked attribute. |
| `address_country` | TEXT | Canonical country. SCD2 tracked attribute. |
| `address_postal_code` | TEXT | Nullable. Postal code retained as text. SCD2 tracked attribute. |
| `segment` | TEXT | Validated customer segment. SCD2 tracked attribute. |
| `signup_date` | DATE | Actual signup date from the version-opening observation. |
| `source_updated_at` | TIMESTAMP | Source update timestamp that opened the version. |
| `valid_from` | TIMESTAMP | Inclusive effective timestamp. |
| `valid_to` | TIMESTAMP | Nullable. Exclusive next-version timestamp. NULL indicates open-ended validity. |
| `is_current` | BOOLEAN | True for the current open-ended version. |
| `source_batch_id` | TEXT | Source batch that introduced the version. |

**Constraints and business rules**

- Unique `(customer_id, valid_from)`.
- Partial unique index on current `customer_id`.
- Historical end must exceed validity start.
- Current flag must agree with null end timestamp.
- Initial batch customers begin on 1 January 2024.
- Newly introduced customers begin at actual signup.
- Subsequent tracked changes begin at source `updated_at`.

Customer contact details and marketing preferences are excluded from the mart.

## 2. `mart.dim_product`

**Grain:** One row per accepted product identifier.

**Strategy:** SCD Type 1.

**Population:** 220 products.

| Column | Type | Definition and source |
|---|---|---|
| `product_key` | UUID | PK. Deterministic MD5-derived UUID from product identity. |
| `product_id` | TEXT | UQ. Source catalogue business identifier. |
| `sku` | TEXT | Nullable. Normalized uppercase stock-keeping unit. |
| `product_name` | TEXT | Nullable. Product description from the latest accepted observation. |
| `category` | TEXT | Validated product category. |
| `brand` | TEXT | Nullable. Normalized brand name. |
| `unit_cost` | NUMERIC | Latest accepted unit acquisition cost, nonnegative. |
| `list_price` | NUMERIC | Latest accepted catalogue price, nonnegative. |
| `is_active` | BOOLEAN | Current catalogue activity indicator. |
| `source_updated_at` | TIMESTAMP | Latest accepted catalogue update timestamp. |
| `source_batch_id` | TEXT | Batch supplying the selected product state. |

Transaction selling prices are independently preserved in the fact table.

## 3. `mart.dim_date`

**Grain:** One row per calendar day.

**Population:** 762 calendar days.

Generated from complete calendar months spanning the earliest and latest accepted orders.

| Column | Type | Definition and source |
|---|---|---|
| `date_key` | INTEGER | PK. Generated calendar identifier in `YYYYMMDD` format. |
| `full_date` | DATE | UQ. Calendar date. |
| `calendar_year` | INTEGER | Calendar year. |
| `calendar_quarter` | INTEGER | Quarter from 1 to 4. |
| `month_number` | INTEGER | Month from 1 to 12. |
| `month_name` | TEXT | Full month name. |
| `month_start` | DATE | First calendar day of the month. |
| `year_month` | TEXT | `YYYY-MM` reporting label. |
| `iso_year` | INTEGER | ISO week-numbering year. |
| `iso_week` | INTEGER | ISO week number. |
| `day_of_month` | INTEGER | Calendar day within the month. |
| `iso_day_of_week` | INTEGER | Monday 1 through Sunday 7. |
| `day_name` | TEXT | Full weekday name. |
| `is_weekend` | BOOLEAN | True for Saturday and Sunday. |

The generated calendar extends through January 2026. Available transaction coverage ends earlier, so cohort completeness uses the source ingestion watermark.

## 4. `mart.fact_order_items`

**Grain:** One row per accepted order line.

**Population:** 33,273 order lines representing 16,804 distinct orders.

### Identifiers and order attributes

| Column | Type | Definition and source |
|---|---|---|
| `order_item_id` | BIGINT | PK. Accepted source order-line identifier. |
| `order_id` | TEXT | Order business identifier from the accepted line. |
| `customer_key` | UUID | FK to the customer version effective at order time. |
| `product_key` | UUID | FK to the corresponding product dimension row. |
| `date_key` | INTEGER | FK to the order event calendar date. |
| `order_ts` | TIMESTAMP | Parsed order event timestamp from the accepted header. |
| `status` | TEXT | Latest accepted order status. |
| `channel` | TEXT | Normalized sales channel. |
| `payment_method` | TEXT | Nullable. Normalized payment method. |
| `discount_code` | TEXT | Nullable. Normalized discount code. NULL represents no code. |
| `currency` | TEXT | Validated USD currency code. |

### Financial attributes and measures

| Column | Type | Definition and source |
|---|---|---|
| `quantity` | BIGINT | Accepted quantity greater than zero. |
| `unit_price` | NUMERIC | Nonnegative transaction selling price from the order line. |
| `discount_pct` | NUMERIC | Source discount percentage between 0 and 100. |
| `unit_cost` | NUMERIC | Nonnegative applicable product dimension cost. |
| `gross_line_value` | NUMERIC | Quantity × transaction unit price. |
| `discount_amount` | NUMERIC | Gross line value minus net line value. |
| `net_line_value` | NUMERIC | Quantity × unit price × (1 − discount percentage / 100). |
| `total_cost` | NUMERIC | Quantity × unit cost. |
| `gross_margin` | NUMERIC | Net line value minus total cost. |
| `recognized_revenue` | NUMERIC | Net line value for delivered orders, otherwise zero. |
| `recognized_margin` | NUMERIC | Gross margin for delivered orders, otherwise zero. |
| `returned_value` | NUMERIC | Positive net line value for returned orders, otherwise zero. |

### Source lineage

| Column | Type | Definition and source |
|---|---|---|
| `order_ingested_at` | TIMESTAMP | Source ingestion time of the selected header. |
| `order_batch_id` | TEXT | Source batch supplying the latest accepted header. |
| `order_source_file` | TEXT | Original header filename. |
| `order_source_row_number` | INTEGER | Original header record position. |
| `line_batch_id` | TEXT | Source batch supplying the accepted order line. |
| `line_source_file` | TEXT | Original order-line filename. |
| `line_source_row_number` | INTEGER | Original order-line record position. |

### Status treatment

| Status | Recognized revenue | Recognized margin | Returned value |
|---|---|---|---|
| Delivered | Net line value | Gross margin | 0 |
| Returned | 0 | 0 | Net line value |
| Cancelled | 0 | 0 | 0 |
| Pending | 0 | 0 | 0 |
| Shipped | 0 | 0 | 0 |

All accepted statuses retain transaction values. Shipping is excluded from financial measures.

## 5. Supporting tables

| Table | Grain and responsibility |
|---|---|
| `raw.customers` | Immutable customer observation with flattened address. |
| `raw.products` | Immutable product catalogue observation. |
| `raw.orders` | Immutable order-header observation. |
| `raw.order_items` | Immutable transaction-line observation. |
| `staging.quarantine` | Rejected observation per validation scope and source identity, with rejection reasons. |
| `audit.pipeline_runs` | One row per pipeline invocation and execution step. |
| `audit.quality_results` | One row per invocation and quality check, including failed and skipped outcomes. |

Raw tables use the composite primary key `(_batch_id, _source_file, _source_row_number)`.

Staging views in `02_staging.sql` normalize and deduplicate observations; `03_validation.sql` resolves accepted entities and records current and arrival-time rejection evidence. See [Data Quality Report](DATA_QUALITY_REPORT.md) for reconciliation.
