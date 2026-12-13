# Data Dictionary

Document every **mart** table. Staging tables can be summarised briefly.

## mart.dim_customer
Grain: one row per customer **version** (SCD Type 2).

| Column | Type | Description | Source / rule |
|---|---|---|---|
| customer_sk | | Surrogate key | Generated |
| customer_id | | Business key | customers.json |
| ... | | | |

## mart.dim_product
Grain:

| Column | Type | Description | Source / rule |
|---|---|---|---|

## mart.dim_date
Grain: one row per calendar day.

| Column | Type | Description | Source / rule |
|---|---|---|---|

## mart.fact_order_items
Grain: one row per order line.

| Column | Type | Description | Source / rule |
|---|---|---|---|

## Audit / quality tables
| Table | Purpose |
|---|---|
| pipeline_runs | |
| dq_results | |
| quarantine_* | |
