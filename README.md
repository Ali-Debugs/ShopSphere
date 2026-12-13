# ShopSphere — Data Engineering Assessment

Welcome! This is a **3-day take-home task** for the Data Engineering internship. You will build a small but complete data platform on your own laptop: ingest raw data, clean and model it, test it, answer business questions with SQL, build a dashboard, and document everything like a real project.

| | |
|---|---|
| **Duration** | 3 calendar days from the time you receive the email |
| **Effort** | **12–15 hours in total.** Do not go beyond 15 hours. Scope down and write down what you would do next. |
| **Cost** | Everything must run on **free tools** on your local machine |
| **AI tools** | **Allowed and encouraged.** How *well* you use AI is part of the score (see [AI usage](#7-ai-usage-rules)) |
| **Submission** | A new branch `submission/<firstname-lastname>` and a Pull Request to `main` (do **not** merge) |
| **Work alone** | This is an individual task. Each candidate gets a different data seed, so results will differ. |

---

## 1. The business scenario

**ShopSphere** is an online store selling electronics, fashion, home, beauty, sports and books in 5 countries. Today, its data sits in exports from 3 systems:

| Source | File | Format | Notes |
|---|---|---|---|
| CRM API | `customers.json` | Nested JSON | Customer profile; address and segment can change over time |
| Product catalogue | `products.csv` | CSV | Prices change over time |
| Order system | `orders.csv`, `order_items.csv` | CSV | One order has many items; status changes after the order is placed |

Management wants a **trusted analytics database and a dashboard** that answers questions about revenue, customers, products and returns. You are the data engineer who builds it.

The data arrives in **two batches**:

- `batch_01` — the initial full load (orders from Jan 2024 to Dec 2025)
- `batch_02` — the next day's **incremental** load: new orders, late-arriving orders, order status updates, changed customer addresses/segments and changed product prices

> ⚠️ The data is **intentionally dirty** (duplicates, mixed date formats, inconsistent country names, missing values, bad quantities, orphan keys, prices stored as text, and more). Finding, handling and documenting these issues is a core part of the task. Do not edit the generator to "fix" the data.

---

## 2. Getting started

```bash
# 1. Clone the repo and create YOUR branch
git clone https://github.com/waleedali-dra-clients/de-task.git
cd de-task
git checkout -b submission/<firstname-lastname>

# 2. Create a virtual environment (Python 3.10+)
python -m venv .venv
source .venv/bin/activate          # Windows: .venv\Scripts\activate
pip install -r requirements.txt

# 3. Generate your data with the seed from your email
python data_generator/generate_data.py --seed <YOUR_SEED> --out data/raw
```

Raw data goes to `data/raw/` which is git-ignored. **Never commit raw data.** Anyone must be able to regenerate it with your seed.

### Pick ONE database (all free)

| Option | How |
|---|---|
| **PostgreSQL** (recommended) | Install locally, or run `docker compose up -d postgres` |
| **MySQL 8** | Local install or Docker |
| **SQL Server** Developer / Express | Local install or Docker |

Copy `.env.example` to `.env` and fill in your connection details. **Never commit `.env`.** Explain your choice in `docs/DESIGN_DECISIONS.md`.

### Pick ONE dashboard tool (all free)

Metabase (open source, `docker compose up -d metabase`), Apache Superset, Power BI Desktop, Grafana, or Looker Studio (export your mart tables to Google Sheets/CSV for this one).

---

## 3. What you must build

Use the suggested folder structure (you may change it if you explain why):

```
de-task/
├── config/             # settings (no secrets)
├── data_generator/     # provided — do not change
├── src/
│   ├── ingestion/      # load raw files into the database
│   ├── transform/      # cleaning + modelling
│   ├── quality/        # data quality checks
│   ├── utils/          # db connection, logging, helpers
│   └── pipeline.py     # ONE entry point that runs everything
├── sql/
│   ├── ddl/            # CREATE TABLE / VIEW scripts
│   └── analytics/      # one .sql file per business question
├── dashboards/         # screenshots + exported dashboard file
├── tests/              # pytest tests
└── docs/               # all documentation (templates provided)
```

### Part A — Plan the project (project life cycle)
1. Fill in `docs/PROJECT_PLAN.md`: requirements, assumptions, scope (in / out), risks, and a task breakdown with time estimates. Do this **before** you code.
2. Draw an **architecture diagram** (Mermaid in markdown, draw.io or Excalidraw) showing sources → layers → dashboard.
3. Profile the raw data and record what you found in `docs/DATA_QUALITY_REPORT.md` (row counts, nulls, duplicates, odd values).
4. At the end, add a short **retrospective**: estimate vs actual, what went well, what you would do next.

### Part B — Ingestion (Python)
1. Load every raw file into a `raw` (landing) schema **as-is**, plus audit columns: `_batch_id`, `_source_file`, `_loaded_at`.
2. Flatten the nested JSON (`address.*`).
3. The load must be **idempotent**: running the same batch twice must not create duplicates.
4. Record every run in a `pipeline_runs` (or similar) audit table: batch, step, start/end time, rows read/written/rejected, status.

### Part C — Transform and model
Build layers: **raw → staging (clean) → mart (star schema)**. You may use pure Python + SQL, or dbt-core for the SQL part (ingestion must still be Python).

**Staging (cleaning)** — at minimum: correct data types, trim/case fixes, one canonical country name, parse all date formats into one timestamp, remove exact duplicates, prices as numbers, lower-case status and channel values.

**Mart (star schema)**:

| Table | Requirement |
|---|---|
| `dim_customer` | **SCD Type 2** — keep history of address/segment changes (`valid_from`, `valid_to`, `is_current`, surrogate key) |
| `dim_product` | SCD Type 1 or 2 — your choice, justify it |
| `dim_date` | Generated calendar table |
| `fact_order_items` | Grain: **one row per order line**. Includes quantity, unit price, discount, net revenue, cost, margin, and the correct customer/product surrogate keys |
| `fact_orders` *(optional)* | Order-level fact or view |

**Business rules** (use these, and write down any extra assumption you make):
- `net_revenue = quantity × unit_price × (1 − discount_pct / 100)` — shipping is excluded
- `gross_margin = net_revenue − quantity × unit_cost`
- Orders with status `cancelled` are **not** revenue. `returned` orders are reported separately as returns
- If the same `order_id` arrives more than once, the record with the latest `ingested_at` wins
- Rows that break rules (negative quantity, unknown product/customer, future dates) go to a **quarantine/rejected** table with a reason — do not silently drop them
- Some dates are ambiguous (e.g. `03/04/2025`). Decide how to handle them and document the decision

**Incremental load (`batch_02`)**: run the pipeline for batch 2 and show that new orders are inserted, status updates are applied, late-arriving orders land in the right month, customer changes create new SCD2 versions, and nothing is double-counted.

### Part D — Data quality and testing
1. At least **8 automated data quality checks** (e.g. not-null keys, unique keys, referential integrity, accepted values, value ranges, freshness, row-count reconciliation raw vs mart). Results must be stored in a table and fail loudly when a critical check fails.
2. At least **6 pytest tests** for your transformation logic (e.g. date parser, country mapper, SCD2 logic, dedup logic). `pytest` must pass.

### Part E — Orchestration and operations
1. One command runs the whole pipeline, e.g.:
   ```bash
   python -m src.pipeline --batch batch_01
   python -m src.pipeline --batch batch_02
   ```
2. Use proper logging (not just `print`), config from `.env`/`config/`, and clear error handling.
3. **Bonus (optional):** Docker Compose for the whole stack, a GitHub Actions workflow running tests/linting, or an orchestrator (Prefect / Airflow / Dagster).

### Part F — Analytical SQL
Write one file per question in `sql/analytics/` (e.g. `q01_monthly_revenue.sql`). Each file starts with a comment stating the question and your assumptions. Use CTEs and window functions where they fit.

1. Monthly net revenue, number of orders, average order value (AOV) and month-over-month growth %.
2. Top 5 products by net revenue **within each category** (use a ranking window function).
3. Net revenue and order count by country and channel.
4. Monthly customer **cohort retention**: by first-order month, % of customers who ordered again in months 1–6.
5. **RFM segmentation**: score customers on recency, frequency and monetary value (1–5) and count customers per segment.
6. Repeat purchase rate and average days between a customer's consecutive orders.
7. Return rate and cancellation rate by category, with revenue lost to returns.
8. Discount effectiveness: AOV and margin % for orders with each discount code vs no code.
9. Gross margin and margin % by category and brand; flag anything with margin below 15%.
10. Using SCD2: for customers who changed segment in `batch_02`, show revenue attributed to their **old** vs **new** segment (point-in-time join).

### Part G — Dashboard
Build a dashboard on top of your **mart tables** (not raw data) with at least **2 pages/tabs and 6 visuals**:
- **Executive overview** — KPIs (net revenue, orders, AOV, margin %), monthly trend, revenue by country/channel
- **Customer & product insights** — cohort retention, RFM segments, top products, returns by category
- At least one filter (date range, country or category)

Put **screenshots** in `dashboards/` and, if your tool allows, the exported dashboard file. Write **3–5 business insights** you found in `docs/INSIGHTS.md`.

### Part H — Documentation
Add a `SOLUTION.md` in the repo root (keep this README unchanged) that lets a stranger run your project from zero: prerequisites, setup, how to run both batches, how to run tests, and how to open the dashboard. Fill in the templates in `docs/`:

| File | What goes in it |
|---|---|
| `docs/PROJECT_PLAN.md` | Requirements, scope, risks, task plan, retrospective |
| `docs/DESIGN_DECISIONS.md` | Key decisions with options considered and why (ADR style) |
| `docs/DATA_DICTIONARY.md` | Every mart table and column: type, meaning, source |
| `docs/DATA_QUALITY_REPORT.md` | Issues found, how each was handled, counts before/after |
| `docs/INSIGHTS.md` | 3–5 business findings from the dashboard |
| `docs/AI_USAGE.md` | Your AI log (see section 7) |
| `docs/TIMESHEET.md` | Hours per day and per activity |

---

## 4. Suggested 3-day plan

| Day | Hours | Focus |
|---|---|---|
| **Day 1** | 4–5 h | Read the brief, plan (Part A), set up DB + Python, generate data, profile it, build ingestion (Part B) |
| **Day 2** | 5 h | Staging + star schema, SCD2, incremental load, data quality checks and tests (Parts C, D, E) |
| **Day 3** | 4–5 h | Analytical SQL, dashboard, documentation, retrospective, open the Pull Request (Parts F, G, H) |

If you are running out of time, **a smaller solution that works and is well documented beats a big one that is half-finished.** List what you skipped in the retrospective.

---

## 5. How to submit

1. Work on your branch `submission/<firstname-lastname>` only. Do not push to `main` and do not touch the other candidate's branch.
2. Commit **small and often** with clear messages (e.g. `feat(ingestion): idempotent load for orders`). One giant commit at the end loses marks.
3. Do **not** commit raw data, `.env`, passwords, virtual environments or large binaries.
4. Push and open a **Pull Request to `main`** using the PR template. **Do not merge it.**
5. Reply to the assessment email with the PR link before the deadline.
6. Be ready for a **20–30 minute walkthrough**: demo the pipeline, explain your design, and make a small live change.

Work pushed after the deadline will not be reviewed.

---

## 6. How you will be evaluated

| Area | Points |
|---|---|
| Data modelling and transformation (star schema, SCD2, business rules) | 20 |
| Ingestion, incremental load and idempotency | 15 |
| Data quality checks and testing | 15 |
| Analytical SQL (correctness and SQL skill) | 15 |
| Dashboard and business insights | 10 |
| Documentation and project life cycle (plan, decisions, git history, PR) | 10 |
| AI usage effectiveness | 10 |
| Code quality and operations (structure, config, logging, one-command run) | 5 |
| **Total** | **100** |
| Bonus: Docker, CI, orchestrator, dbt, anything that impresses | up to +10 |

Full details: [`docs/EVALUATION_RUBRIC.md`](docs/EVALUATION_RUBRIC.md). Before you submit, go through [`docs/SUBMISSION_CHECKLIST.md`](docs/SUBMISSION_CHECKLIST.md).

---

## 7. AI usage rules

You **may** use any AI tool (ChatGPT, Claude, Copilot, Cursor, Gemini, etc.). We want to see that you use it like a strong engineer: to move faster, **not** to replace your thinking.

**You must keep `docs/AI_USAGE.md` up to date** (template provided). For each important use, record:
- the tool and what you used it for
- your prompt (or a short summary of it)
- what you **accepted, changed or rejected**, and why
- **how you verified** the output (ran it, tested it, checked row counts, read the docs)
- roughly how much time it saved

What scores well:
- Clear, specific prompts with context (schema, sample rows, the exact error)
- Using AI for the right things: boilerplate, debugging, test cases, SQL review, docs drafts
- Catching and fixing AI mistakes, and saying so
- Every line in your repo is something **you can explain** in the walkthrough

What scores badly:
- Code you cannot explain
- Generic AI text in docs that does not match your actual solution
- No verification of AI output
- Hiding AI use (honest logs are rewarded, not punished)

Never paste passwords or secrets into an AI tool.

---

## 8. FAQ

**Can I use pandas / Polars / DuckDB / dbt?** Yes. The final data must live in PostgreSQL, MySQL or SQL Server.

**Windows or Mac?** Both are fine. Make your run instructions work on your OS and say which one you used.

**I found something unclear.** Make a reasonable assumption, write it in `docs/PROJECT_PLAN.md`, and move on. Asking questions by email is also fine, but don't wait for an answer to keep working.

**I am going over 15 hours.** Stop, document what is missing, and submit. Respecting the time box is part of the evaluation.

Good luck, and have fun building it! 🚀
