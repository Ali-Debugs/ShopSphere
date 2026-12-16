# ShopSphere — Solution

**Candidate:** Ali Jabbar · **Seed:** 101 · **Branch:** `submission/ali-jabbar`

This solution uses Python ingestion and orchestration, PostgreSQL 16 SQL transformations and Metabase. It implements both batches, raw/staging/mart, quarantine, SCD2 customer attribution, SCD1 products, date and order-line facts, persisted quality checks, ten analytical queries and a two-tab dashboard. No dbt or Airflow is needed.

## Repository map

| Path | Purpose |
|---|---|
| `data_generator/` | Original seed-based generator |
| `scripts/profile_data.py` | Source profiling |
| `src/ingestion/load_raw.py` | Raw ingestion |
| `src/pipeline.py` | One-command orchestration |
| `src/quality/run_checks.py` | Quality execution and outcomes |
| `sql/ddl/01_raw_and_audit.sql` – `05_fact_order_items.sql` | Ordered schemas, normalization, validation, dimensions and fact |
| `sql/quality/01_checks.sql` | Automated SQL checks |
| `sql/analytics/` | Ten business questions |
| `tests/test_transformations.py` | PostgreSQL-backed tests |
| `dashboards/` | Screenshots and PDF exports |
| `docs/` | Plan, design, dictionary, quality, insights, AI log and timesheet |

See [architecture and plan](docs/PROJECT_PLAN.md), [design decisions](docs/DESIGN_DECISIONS.md), [data dictionary](docs/DATA_DICTIONARY.md) and [quality report](docs/DATA_QUALITY_REPORT.md).

## Quick start and verification

The pipeline was verified from an empty isolated `shopsphere_transition` database with both batches, both replay directions, and an intentional quality failure. The isolated pytest suite also passed. The final reproduction instructions were checked against the implementation and all ten saved Metabase questions. A separate fresh-checkout installation of this complete guide was not repeated.

### 1. Prerequisites

| Component | Requirement |
|---|---|
| Operating system used | macOS |
| Python | 3.10+ (tested on 3.14.6) |
| Database | PostgreSQL 16 |
| Container runtime | Docker with Docker Compose |
| Dashboard | Metabase `v0.63.19` |
| Seed | `101` |

Declared Python dependencies:

```text
pandas>=2.0
SQLAlchemy>=2.0
python-dotenv>=1.0
pytest>=8.0
psycopg2-binary>=2.9
```

The repository specifies minimum dependency versions, not a lockfile. The following local runtime versions were confirmed during final verification; they describe the tested environment, not a claim that all newer versions work.

| Component | Tested version |
|---|---|
| macOS kernel | Darwin 27.2.0 |
| Python | 3.14.6 |
| PostgreSQL | 16.15 |
| Docker Compose | v5.5.1 |
| Metabase | v0.63.19 |
| pandas | 3.1.2 |
| SQLAlchemy | 2.1.10 |
| python-dotenv | 1.2.4 |
| pytest | 9.2.0 |
| psycopg2-binary | 2.9.13 |

### 2. Environment setup

From a fresh checkout of `submission/ali-jabbar`, enter the repository root. Run all shell commands from that directory unless otherwise noted.

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
```

Create the local configuration file on a fresh checkout:

```bash
cp -n .env.example .env
```

Configure it privately. Set `DB_ENGINE=postgresql`, `DB_NAME=shopsphere`, `DB_USER=de_user` (or another local account), and choose a local password; use the same values for Docker and Python. Do not commit `.env`. The examples assume a fresh PostgreSQL volume; changing `.env` does not change credentials already initialized in an existing volume.

| Variable | Purpose |
|---|---|
| `DB_ENGINE` | Present in the starter template; not used by the pipeline. |
| `DB_HOST` | `localhost` for host-side Python execution. |
| `DB_PORT` | `5432` with the supplied Compose mapping. |
| `DB_NAME` | Local assessment database name. |
| `DB_USER` | Local PostgreSQL account. |
| `DB_PASSWORD` | Corresponding private credential. |
| `RAW_DATA_DIR` | `data/raw` |
| `LOG_LEVEL` | `INFO` |

Existing shell environment variables take precedence over dotenv values.

### 3. Start PostgreSQL

```bash
docker compose up -d postgres
```

```bash
docker compose ps
```

Check database availability:

```bash
docker compose exec -T postgres sh -c \
'pg_isready -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
```

Expected response includes `accepting connections`.

### 4. Generate the assessment data

```bash
python data_generator/generate_data.py --seed 101 --out data/raw
```

The supplied generator creates both batches. Raw data remains outside the submitted source.

### 5. Execute the complete pipeline

Initial load:

```bash
python -m src.pipeline --batch batch_01
```

Incremental load:

```bash
python -m src.pipeline --batch batch_02
```

Execute sequentially. Wait for the successful pipeline completion message before starting another invocation.

#### Execution order

| Step | Implementation |
|---|---|
| 1 | Initialize raw and audit schemas through `01_raw_and_audit.sql`. |
| 2 | Load four source files using Python ingestion. |
| 3 | Validate batch completeness against ingestion audit records. |
| 4 | Execute `02_staging.sql`. |
| 5 | Execute `03_validation.sql`. |
| 6 | Execute `04_dimensions.sql`. |
| 7 | Execute `05_fact_order_items.sql`. |
| 8 | Run `sql/quality/01_checks.sql` through Python. |
| 9 | Persist audit evidence and publish successful models. |

#### Database impact

- Raw file loads commit individually.
- Validation reconstructs quarantine from accumulated history.
- Dimensions and fact are refreshed together.
- Transformation and quality checks share a repeatable-read transaction.
- Critical failures roll back the transformation transaction.
- Failure evidence is subsequently persisted using a separate transaction.
- The CLI returns a nonzero exit code on failure.

**Do not execute `04_dimensions.sql` independently.** It clears all four mart tables before the fact population step.

### 6. Expected cumulative results

| Measure | Verified result |
|---|---:|
| Raw observations | 54,129 |
| Normalized staging observations | 53,749 |
| Removed duplicates | 380 |
| Current rejected observations | 534 |
| Historical arrival evidence | 192 |
| Total quarantine entries | 726 |
| Customer versions | 2,770 |
| Distinct customers | 2,650 |
| Historical customer versions | 120 |
| Products | 220 |
| Calendar dates | 762 |
| Accepted order headers | 16,847 |
| Represented fact orders | 16,804 |
| Fact lines | 33,273 |
| Critical quality checks passed | 16 |
| Informational checks passed | 3 |

All 43 accepted headers absent from the fact had every associated line rejected.

### 7. Verify pipeline results

```bash
docker compose exec -T postgres sh -c \
'psql -X -v ON_ERROR_STOP=1 \
-U "$POSTGRES_USER" -d "$POSTGRES_DB"' <<'SQL'

BEGIN READ ONLY;

SELECT batch_id, step, status,
       rows_read, rows_written, rows_rejected
FROM audit.pipeline_runs
WHERE run_id = (
    SELECT run_id
    FROM audit.pipeline_runs
    WHERE step = 'pipeline'
    ORDER BY started_at DESC
    LIMIT 1
)
ORDER BY started_at;

SELECT severity, outcome, count(*) AS checks
FROM audit.quality_results
WHERE run_id = (
    SELECT run_id
    FROM audit.pipeline_runs
    WHERE step = 'pipeline'
    ORDER BY started_at DESC
    LIMIT 1
)
GROUP BY severity, outcome
ORDER BY severity, outcome;

SELECT validation_scope, source_table, count(*) AS observations
FROM staging.quarantine
GROUP BY validation_scope, source_table
ORDER BY validation_scope, source_table;

SELECT
    count(*) AS fact_lines,
    count(DISTINCT order_id) AS represented_orders,
    count(DISTINCT order_id)
        FILTER (WHERE status = 'delivered') AS delivered_orders,
    round(sum(recognized_revenue), 2) AS revenue,
    round(sum(recognized_margin), 2) AS recognized_margin,
    round(sum(returned_value), 2) AS returned_value
FROM mart.fact_order_items;

COMMIT;

SQL
```

#### Financial baseline

| Metric | Verified value |
|---|---:|
| Delivered orders | 9,417 |
| Purchasing customers | 2,452 |
| Recognized revenue | $10,395,365.58 |
| AOV | $1,103.89 |
| Recognized margin | $2,773,849.34 |
| Weighted gross margin | 26.68% |
| Returned value | $2,026,521.30 |
| All-status transaction value | $18,489,315.40 |

### 8. Demonstrate replay

```bash
python -m src.pipeline --batch batch_02
```

```bash
python -m src.pipeline --batch batch_01
```

Both executions should insert zero additional raw records and preserve cumulative business results.

Previously verified replay fingerprints were identical for all four mart tables and quarantine.

### 9. Execute analytical SQL

Example:

```bash
docker compose exec -T postgres sh -c \
'psql -X -v ON_ERROR_STOP=1 \
-U "$POSTGRES_USER" -d "$POSTGRES_DB"' \
< sql/analytics/q01_monthly_revenue.sql
```

All ten queries can be executed sequentially:

```bash
for query in sql/analytics/q*.sql; do
    printf '\n%s\n' "$query"

    docker compose exec -T postgres sh -c \
    'psql -X -v ON_ERROR_STOP=1 \
    -U "$POSTGRES_USER" -d "$POSTGRES_DB"' \
    < "$query" || break
done
```

#### Analytical query index

| File | Business question |
|---|---|
| `q01_monthly_revenue.sql` | Monthly revenue, delivered orders, AOV and MoM growth. |
| `q02_top_products.sql` | Top five products within each category. |
| `q03_country_channel.sql` | Historical geography and channel performance. |
| `q04_cohort_retention.sql` | Monthly cohort retention over six follow-up months. |
| `q05_rfm.sql` | Deterministic RFM quintile segmentation. |
| `q06_repeat_purchase.sql` | Repeat purchasing and consecutive purchase intervals. |
| `q07_returns_cancellations.sql` | Category-specific return rates, cancellation rates and lost revenue. |
| `q08_discount_effectiveness.sql` | Discount-code AOV and weighted margin comparison. |
| `q09_category_brand_margin.sql` | Category and brand margins below the 15% threshold. |
| `q10_segment_changes.sql` | Historical revenue attribution across segment changes. |

## Tests

Source: [tests/test_transformations.py](tests/test_transformations.py).

### 1. Isolation requirements

The test fixture explicitly requires:

- `SHOPSPHERE_TEST_DB=shopsphere_test`.
- A local database host.
- A database distinct from the configured primary database.
- No existing `raw`, `staging`, `mart` or `audit` schemas.

It uses synthetic fixtures and the actual PostgreSQL transformation modules.

### 2. Create the isolated database

Check availability:

```bash
docker compose exec -T postgres sh -c \
'psql -X -U "$POSTGRES_USER" -d postgres' <<'SQL'
SELECT datname
FROM pg_database
WHERE datname = 'shopsphere_test';
SQL
```

On a fresh installation, create it if absent:

```bash
docker compose exec -T postgres sh -c \
'createdb -U "$POSTGRES_USER" shopsphere_test'
```

An existing empty, correctly configured isolated database can be reused. Never point pytest at the primary assessment database.

### 3. Execute pytest

```bash
SHOPSPHERE_TEST_DB=shopsphere_test \
python -m pytest -q tests/test_transformations.py
```

Expected on successful isolated run:

```text
10 passed
```

The candidate previously confirmed successful isolated testing and fixture rollback.

### 4. Actual test coverage

| Test | Behaviour |
|---|---|
| `test_day_first` | Day-first ambiguous timestamp parsing |
| `test_invalid_date` | Invalid calendar date handling |
| `test_country` | Country canonicalization |
| `test_deduplication` | Duplicate order-line removal |
| `test_null_changes` | Null-safe SCD2 change detection |
| `test_change_boundary` | Historical customer attribution at validity boundaries |
| `test_latest_header_keeps_original_line` | Later header updates retaining original lines |
| `test_recognition` | Revenue, cost, discount, return and margin rules |
| `test_missing_header_evidence` | Missing-line and rejected-line classification |
| `test_critical_failure_keeps_evidence` | Critical failure, rollback and persisted check evidence |

## Metabase dashboard setup

### 1. Version and startup configuration

The implementation used:

| Setting | Value |
|---|---|
| Metabase image | `metabase/metabase:v0.63.19` |
| Supplied Compose image | `metabase/metabase:latest` |
| Container name | `shopsphere_metabase` |
| Published port | `3000` |
| Database service | `postgres` |
| PostgreSQL image | `postgres:16` |
| PostgreSQL port | `5432` |
| Dashboard schema | `mart` |

The active Metabase version was confirmed during final runtime verification.

The original Compose file remains unchanged.

For a fresh reviewer installation with image downloads available, obtain the exact image:

```bash
docker pull metabase/metabase:v0.63.19
```

The candidate already had this image locally.

Start PostgreSQL first, then apply the temporary image override:

```bash
docker compose -f docker-compose.yml -f - \
up -d --no-deps --pull never metabase <<'YAML'
services:
  metabase:
    image: metabase/metabase:v0.63.19
YAML
```

Open [http://localhost:3000](http://localhost:3000).

Complete local administrator onboarding and select PostgreSQL.

### 2. Database connection

| Field | Configuration |
|---|---|
| Display name | ShopSphere Analytics |
| Host | `postgres` |
| Port | `5432` |
| Database | Primary database configured by `DB_NAME` |
| Username | Existing local database account |
| Password | Existing private database credential |
| Schemas | Only `mart` |
| SSL | Off for this local configuration |
| SSH tunnel | Off |

The host-side Python application uses the published PostgreSQL port. Metabase reaches PostgreSQL through the Compose service network.

The primary database and independently validated transition database previously produced identical mart fingerprints.

### 3. Dashboard structure

**Collection:** ShopSphere Analytics

**Dashboard:** ShopSphere — Business Performance

| Tab | Visualization | Type |
|---|---|---|
| Executive Overview | Recognized Revenue | Number |
| Executive Overview | Delivered Orders | Number |
| Executive Overview | Average Order Value | Number |
| Executive Overview | Gross Margin % | Percentage |
| Executive Overview | Monthly Revenue Trend — January 2026 Partial | Line |
| Executive Overview | Revenue by Country and Channel | Grouped bar |
| Customer and Product Insights | Customer Cohort Retention | Conditional-format table |
| Customer and Product Insights | RFM Customer Segments | Table with customer data bars |
| Customer and Product Insights | Top 5 Products by Category | Table with revenue data bars |
| Customer and Product Insights | Return and Cancellation Rates by Category | Grouped bar |

### 4. Filter configuration

| Setting | Channel | Category |
|---|---|---|
| Variable | `channel` | `category` |
| Variable type | Field Filter | Field Filter |
| Field | `mart.fact_order_items.channel` | `mart.dim_product.category` |
| Widget | String | String |
| Selection | Dropdown list | Dropdown list |
| Required | No | No |
| Default | Empty | Empty |
| Connections | All six executive cards | Product ranking and return/cancellation cards |

The cohort and RFM questions remain independent of the Category filter.

### Build and format the dashboard

1. Create the `ShopSphere Analytics` collection and ten native SQL questions using the blocks below. For filtered questions, set the variable type to Field Filter and map the physical field exactly as in the filter table. Leave required off and default empty. The unaliased fact/product tables allow the field mapping to resolve in SQL.
2. Create `ShopSphere — Business Performance` with the two tabs listed above. On Executive Overview, arrange four number KPIs above the monthly line and grouped country/channel bars. On Customer and Product Insights, place the cohort matrix across the width, RFM and top products side by side, and returns/cancellations below.
3. In dashboard edit mode add Channel and Category dropdown filters (Text or Category). Map Channel to the six executive questions and Category to the two product/return questions. Leave cohort and RFM disconnected. Restrict visibility to the appropriate tab if supported.
4. Format amounts as USD, counts as integers and decimal ratios as percentages. Use a common conditional-format gradient for cohort months 1–6, preserving null cells as blank and actual zeros as 0%. Hide redundant individual RFM scores; enable data bars where supported. Set the January 2026 partial-coverage warning. Save.
5. Clear filters and compare to the financial baseline. Channel selections should reconcile to the numbers in [Insights](docs/INSIGHTS.md); Category unfiltered gives 30 products/six categories, Beauty and Electronics each give five products/one category, clearing restores all. Cohort and RFM remain unchanged. The PNG/PDF files show the implemented presentation.

**Persistence note:** Final container inspection confirmed no Metabase storage mounts; the original Compose configuration has no dedicated persistent application-metadata volume. Avoid removing/recreating the Metabase container if you want to retain saved questions; a fresh setup can reconstruct them manually below. PostgreSQL data has its own `pg_data` volume. Do not use `docker compose down -v` on a database you want to keep.


## Dashboard question SQL

The following SQL was supplied during manual implementation and subsequently compared with the ten saved Metabase questions: all ten matched. Channel and Category filter mappings were also confirmed by the candidate. In Metabase, create a native SQL question for each block, select ShopSphere Analytics and save to the collection. The optional `[[AND {{channel}}]]` and `[[AND {{category}}]]` syntax is Metabase-specific and must not be run directly in psql.

### 1. Recognized Revenue

```sql
SELECT
    round(sum(recognized_revenue), 2) AS revenue
FROM mart.fact_order_items
WHERE status = 'delivered'
[[AND {{channel}}]];
```

Visualization: USD number, two decimal places or compact display.

### 2. Delivered Orders

```sql
SELECT
    count(DISTINCT order_id) AS delivered_orders
FROM mart.fact_order_items
WHERE status = 'delivered'
[[AND {{channel}}]];
```

Visualization: Integer with thousands separators.

### 3. Average Order Value

```sql
SELECT
    round(
        sum(recognized_revenue)
        / nullif(count(DISTINCT order_id), 0),
        2
    ) AS average_order_value
FROM mart.fact_order_items
WHERE status = 'delivered'
[[AND {{channel}}]];
```

Visualization: USD number with two decimal places.

### 4. Gross Margin %

```sql
SELECT
    sum(recognized_margin)
    / nullif(sum(recognized_revenue), 0) AS gross_margin_pct
FROM mart.fact_order_items
WHERE status = 'delivered'
[[AND {{channel}}]];
```

Visualization: Percentage with two decimal places. Metabase converts the decimal ratio to percentage display.

### 5. Monthly Revenue Trend

```sql
WITH months AS (
    SELECT DISTINCT month_start
    FROM mart.dim_date
),
sales AS (
    SELECT
        d.month_start,
        sum(recognized_revenue) AS revenue
    FROM mart.fact_order_items
    JOIN mart.dim_date d USING (date_key)
    WHERE status = 'delivered'
    [[AND {{channel}}]]
    GROUP BY d.month_start
)
SELECT
    m.month_start,
    coalesce(s.revenue, 0) AS revenue
FROM months m
LEFT JOIN sales s USING (month_start)
ORDER BY m.month_start;
```

Visualization: Line chart with calendar month on the horizontal axis and USD revenue on the vertical axis.

Use the saved title **Monthly Revenue Trend — January 2026 Partial**. January contains only 1–6 January source coverage.

### 6. Revenue by Country and Channel

```sql
SELECT
    c.address_country AS country,
    channel,
    sum(recognized_revenue) AS revenue
FROM mart.fact_order_items
JOIN mart.dim_customer c USING (customer_key)
WHERE status = 'delivered'
[[AND {{channel}}]]
GROUP BY c.address_country, channel
ORDER BY country, channel;
```

Visualization: Grouped bar chart with country categories and channel series.

### 7. Customer Cohort Retention

```sql
WITH coverage AS (
    SELECT max(order_ingested_at) AS cutoff
    FROM mart.fact_order_items
),
purchases AS (
    SELECT DISTINCT
        c.customer_id,
        d.month_start
    FROM mart.fact_order_items f
    JOIN mart.dim_customer c USING (customer_key)
    JOIN mart.dim_date d USING (date_key)
    WHERE f.status = 'delivered'
),
members AS (
    SELECT
        customer_id,
        min(month_start) AS cohort_month
    FROM purchases
    GROUP BY customer_id
),
follow_up AS (
    SELECT
        m.cohort_month,
        n AS month_number,
        count(*) AS cohort_size,
        (m.cohort_month + (n + 1) * interval '1 month')
            <= coverage.cutoff AS observed,
        count(p.customer_id) AS active
    FROM members m
    CROSS JOIN generate_series(1, 6) AS offsets(n)
    CROSS JOIN coverage
    LEFT JOIN purchases p
        ON p.customer_id = m.customer_id
       AND p.month_start =
           m.cohort_month + n * interval '1 month'
    GROUP BY m.cohort_month, n, coverage.cutoff
),
retention AS (
    SELECT
        cohort_month,
        cohort_size,
        month_number,
        CASE WHEN observed
             THEN active::numeric / cohort_size
        END AS retention_rate
    FROM follow_up
)
SELECT
    to_char(cohort_month, 'YYYY-MM') AS "Cohort",
    max(cohort_size) AS "Customers",
    max(retention_rate) FILTER (
        WHERE month_number = 1
    ) AS "Month 1",
    max(retention_rate) FILTER (
        WHERE month_number = 2
    ) AS "Month 2",
    max(retention_rate) FILTER (
        WHERE month_number = 3
    ) AS "Month 3",
    max(retention_rate) FILTER (
        WHERE month_number = 4
    ) AS "Month 4",
    max(retention_rate) FILTER (
        WHERE month_number = 5
    ) AS "Month 5",
    max(retention_rate) FILTER (
        WHERE month_number = 6
    ) AS "Month 6"
FROM retention
GROUP BY cohort_month
ORDER BY cohort_month;
```

Visualization: Table with percentage formatting and green conditional color ranges.

Expected result: 25 cohorts, 150 follow-up periods, 27 incomplete periods and one observed zero-retention period.

### 8. RFM Customer Segments

```sql
WITH buyers AS (
    SELECT
        c.customer_id,
        max(f.order_ts)::date AS last_purchase,
        count(DISTINCT f.order_id) AS frequency,
        sum(f.recognized_revenue) AS monetary
    FROM mart.fact_order_items f
    JOIN mart.dim_customer c USING (customer_key)
    WHERE f.status = 'delivered'
    GROUP BY c.customer_id
),
measures AS (
    SELECT
        buyers.*,
        reference_date - last_purchase AS recency_days
    FROM buyers
    CROSS JOIN (
        SELECT max(order_ts)::date + 1 AS reference_date
        FROM mart.fact_order_items
    ) cutoff
),
scores AS (
    SELECT
        ntile(5) OVER (
            ORDER BY recency_days DESC, customer_id
        ) AS r,
        ntile(5) OVER (
            ORDER BY frequency, customer_id
        ) AS f,
        ntile(5) OVER (
            ORDER BY monetary, customer_id
        ) AS m
    FROM measures
)
SELECT
    concat(r, f, m) AS "RFM Segment",
    r AS "Recency",
    f AS "Frequency",
    m AS "Monetary",
    count(*) AS "Customers"
FROM scores
GROUP BY r, f, m
ORDER BY count(*) DESC, r DESC, f DESC, m DESC;
```

Visualization: Table displaying RFM Segment and Customers. Hide the three individual score columns and enable data bars for customer counts.

Expected result: 116 segments representing 2,452 purchasing customers.

### 9. Top 5 Products by Category

```sql
WITH sales AS (
    SELECT
        category,
        product_id,
        product_name,
        sum(f.recognized_revenue) AS revenue
    FROM mart.fact_order_items f
    JOIN mart.dim_product USING (product_key)
    WHERE f.status = 'delivered'
    [[AND {{category}}]]
    GROUP BY
        category,
        product_id,
        product_name
),
ranked AS (
    SELECT
        sales.*,
        row_number() OVER (
            PARTITION BY category
            ORDER BY revenue DESC, product_id
        ) AS product_rank
    FROM sales
)
SELECT
    category AS "Category",
    product_rank AS "Rank",
    product_name AS "Product",
    revenue AS "Revenue"
FROM ranked
WHERE product_rank <= 5
ORDER BY category, product_rank;
```

Visualization: Table with USD formatting and data bars on Revenue.

Expected result: 30 products across six categories when unfiltered.

### 10. Return and Cancellation Rates by Category

```sql
WITH category_orders AS (
    SELECT
        category,
        f.order_id,
        f.status
    FROM mart.fact_order_items f
    JOIN mart.dim_product USING (product_key)
    WHERE 1 = 1
    [[AND {{category}}]]
    GROUP BY
        category,
        f.order_id,
        f.status
)
SELECT
    category AS "Category",
    count(*) FILTER (
        WHERE status = 'returned'
    )::numeric / count(*) AS "Return Rate",
    count(*) FILTER (
        WHERE status = 'cancelled'
    )::numeric / count(*) AS "Cancellation Rate"
FROM category_orders
GROUP BY category
ORDER BY "Return Rate" DESC;
```

Visualization: Grouped bar chart with orange return rates and red cancellation rates. Apply percentage formatting.

### 11. Saved dashboard deliverables

All four files exist in the repository.

| File | Purpose |
|---|---|
| [executive_overview.png](dashboards/executive_overview.png) | Executive dashboard screenshot |
| [customer_product_insights.png](dashboards/customer_product_insights.png) | Customer and product dashboard screenshot |
| [executive_overview.pdf](dashboards/executive_overview.pdf) | Executive dashboard PDF export |
| [customer_product_insights.pdf](dashboards/customer_product_insights.pdf) | Customer and product dashboard PDF export |

The PDF files are visual exports, not restorable Metabase definitions. Editable serialization availability was not established for the running edition. The ten verified SQL definitions and the manual reconstruction instructions above provide the reproduction path; all four PNG/PDF artifacts are tracked.

## Design assumptions and scope boundaries

The supplied two-batch assessment is the target. The following choices preserve its required outputs; they do not imply production-grade CDC, financial accounting or continuous availability. See the [design decisions](docs/DESIGN_DECISIONS.md) and [quality report](docs/DATA_QUALITY_REPORT.md) for supporting evidence.

| Decision or assumption | Implication and relationship to the brief |
|---|---|
| Incremental raw ingestion; cumulative downstream reconstruction | A batch_02 header-only status update also updates its original batch_01 fact lines. Both batches and both replays were verified. Part C requires correct incremental outcomes, not incremental SQL merges; the mart is rebuilt, not incrementally upserted. |
| Immutable source batch files | Replay of the same batch/file/row is idempotent. Editing an already ingested file in place is not detected; file checksums would strengthen a production loader. Part B requires replay safety, not mutable-file reconciliation. |
| Product SCD1 | Part C explicitly permits SCD1 or SCD2. Transaction prices remain in the fact; future unit-cost changes could restate earlier margins on a rebuild. No unit-cost changes were observed in the supplied product updates. |
| Initial customer coverage | The initial snapshot is assumed effective from 2024-01-01 while actual signup dates are retained. This addresses 4,987 pre-signup initial orders (31.88% of exploratory eligible revenue), generated with independent date distributions. Later new customers start at signup; subsequent changes use source updated_at. The initial historical attributes are inferred, not proven. Part C requires SCD2 and documented assumptions; this is a modelling judgment, not a prescribed rule. |
| Delivered-only recognition | Cancelled and returned orders are excluded from recognized sales as required, with returns reported separately. Pending and shipped orders are also excluded under an explicit conservative assumption because the brief does not define recognition for them. All accepted line values remain available. Including shipped orders instead would add about $1.96M of net transaction value; this policy materially affects KPIs. |
| Analytical observation boundaries | Cohort completeness uses the latest accepted order-ingestion timestamp as a coverage proxy; January 2026 is partial. RFM uses deterministic customer-ID tie-breaking. Q10 assumes the supplied one-update-per-existing-customer batch pattern; a longer transition history would require explicit transition windows. These assumptions support Part F for this dataset, without claiming general completeness or causal effects. |

## Operational considerations and reproducibility

- The coordinated downstream refresh acquires database locks; concurrent dashboard reads or long-running verification queries can wait. The assessment does not require uninterrupted analytical availability. Run pipeline invocations sequentially.
- Critical quality failures roll back the mart and persist available failure evidence in a separate transaction. A complete database outage may prevent that evidence from being written to the same database.
- Dependency minimums are not a lockfile; the tested runtime versions are recorded above. The existing environment was verified, not every possible Python/package combination.
- PostgreSQL has persistent storage. The Metabase container has no application-data mount, so removing/recreating it can lose saved questions. Do not recreate the working container unnecessarily; manual reconstruction is documented and the SQL was checked against the saved questions. The mandatory screenshots and supported PDF exports are supplied. Editable serialization availability was not confirmed.
- A full isolated pipeline reproduction and tests were previously successful; this consolidated guide was checked against the code and live metadata, not separately rerun from a fresh checkout. The final checks confirmed 67 mart columns, all ten dashboard queries, and preserved starter README/generator files.

No additional feature work is needed for the demonstrated two-batch outcomes. Production improvements above are outside the selected assessment scope; the final submission steps remain the candidate's responsibility.
