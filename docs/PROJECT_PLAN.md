# Project Plan

> Initial plan prepared before implementation; final status and retrospective updated after verification. Original task estimates retained.

**Prepared by** Ali Jabbar<br>
**Seed:** 101  
**Branch:** `submission/ali-jabbar`  
**Status at documentation review** — I verified the pipeline, dimensional models, quality checks, analytics and dashboard locally. I consolidated the documentation using the runtime versions, mart metadata and saved dashboard SQL. My final review and submission were still pending at that checkpoint.

## 1. Requirements

### Functional requirements

- Consolidate the CRM customer JSON, product catalogue, orders and order items from both batches into a trusted analytics database.
- Ingest using Python, flatten nested addresses, preserve original source values and required audit metadata, and make batch replay idempotent.
- Clean and deduplicate staging data; quarantine invalid records with reasons; record execution details and row counts in `pipeline_runs`.
- Build `dim_customer` (SCD2), `dim_product` (SCD1 or SCD2), `dim_date`, and `fact_order_items` at order-line grain with point-in-time customer keys and correct transaction values.
- Process new orders, late-arriving orders, latest order status, product changes and customer history without double counting.
- Apply the specified revenue and gross margin formulas; exclude shipping and cancelled sales from revenue and report returns separately.
- Execute at least eight automated DQ checks with persisted results, critical failure handling and raw-to-mart reconciliation; pass at least six pytest transformation tests.
- Provide ten separate analytical SQL files with assumptions; build two mart-based dashboard pages, at least six visuals and a date range, country or category filter; document three to five evidence-based insights.
- Provide all required documentation, dashboard screenshots and export if supported, and reproducible one-command execution per batch.

### Non-functional requirements

- **Reliability:** identical batch replays do not duplicate business records or regress processed state.
- **Reproducibility:** deterministic source handling, documented setup and dependency versions, seed 101.
- **Observability:** execution and DQ results persist, with meaningful logs and failure status.
- **Maintainability:** readable modular code, explicit data grain, documented assumptions and meaningful Git commits.
- **Security:** no raw data, credentials, `.env`, virtual environments or generated build artifacts in Git.
- **Cost and effort:** free local tools only; maximum 15 actual working hours including planning, verification and documentation. Submit the unmerged PR before the email deadline.

## 2. Scope
| In scope | Out of scope |
|---|---|
| Both generated batches and all four source types | Live API connectors and streaming |
| Python ingestion; PostgreSQL raw, staging and mart layers | Cloud services and distributed processing |
| Incremental raw loads and reproducible analytical transformations | Complex CDC or unnecessary performance optimization |
| Customer SCD2, product/date dimensions, order-line fact | Additional business entities not required by the brief |
| Quarantine, audit, DQ checks, pytest and reconciliation | Automated repair of uncertain source records |
| Ten analytical queries and two Metabase dashboard pages | ML, custom frontend, production deployment |
| Documentation, Git workflow, submission and walkthrough preparation | Airflow/Dagster and CI unless mandatory work is secure and time remains |

## 3. Assumptions

I used the seed-101 profiling results to decide how to handle future dates, unresolved references and customer history. The table records my implementation choices and assumptions. I preserved the original README and source generator.

| Area | Implemented assumption / decision |
|---|---|
| Stack | macOS, Docker Compose (PostgreSQL 16 and Metabase), Python virtual environment, Python CLI, pytest; modular PostgreSQL SQL for staging and mart transformations and DQ checks, executed in dependency order by Python. dbt was dropped after unsuccessful runtime feasibility checks to protect the time budget (ADR-007). |
| Processing | ELT. Incrementally ingest raw files using stable batch/file/row identity, preserving genuine source duplicates. Build deterministic staging and mart models over accumulated raw history; avoid unnecessary incremental model complexity. |
| Source dates | Explicit generator-defined formats: day-first slash timestamps, month-first hyphen dates, year-first ISO and slash dates. Date-only values use midnight; naive timestamps use UTC. Reject unparseable values. |
| Future dates | Compare parsed order timestamp with source `ingested_at`, not system clock or pipeline `_loaded_at`; quarantine violations (33 and 1 unique orders in local profiling). This assumes source ingestion follows the order event. |
| Currency | Normalize USD casing; no FX conversion for this dataset, as validated in the source. |
| Revenue | Delivered-only recognized sales; pending and shipped retained but excluded from recognized revenue. Cancelled excluded and returned reported separately as positive lost sales value. Retain discounted line value and cost for valid lines, and apply shared status-aware measures to analytics. |
| Nulls | Keep optional missing values NULL; normalize blank discount codes to no-code; quarantine missing required keys or financial inputs that cannot be established. Preserve marketing consent unknown separately from false. |
| Deduplication | Remove exact/normalized duplicates as appropriate; latest source `ingested_at` wins for orders. If conflicting latest records share a timestamp, quarantine the unresolved conflict rather than guess. |
| Unknown references | Quarantine unresolved references at batch arrival and dependent order lines. Revalidate referential and temporal validity before recovery; later key existence alone is insufficient. All 55 initial orphan orders match customers in batch_02 but precede signup, so retain their rejection. Preserve original rejection evidence on replay. |
| Initial customer validity | For batch_01 customers, set initial validity to 2024-01-01 (start of order history). Preserve actual signup dates and flag pre-signup anomalies: 4,987 initial orders, with $3,122,112.26 (31.88%) of otherwise eligible exploratory revenue affected. This is an explicit historical coverage assumption, not proof of historical attributes. For new batch_02 customers, initial validity starts at actual signup; quarantine orders before that date (15 batch_02 source orders identified). |
| Customer SCD2 | Derive versions from normalized address/segment changes; later versions effective at source `updated_at`. Use stable surrogate keys and half-open validity intervals; no duplicate versions on replay. |
| Product SCD | Type 1: 25 existing product IDs received in batch_02 with zero observed cost changes; preserve order-item unit price and applicable cost in fact. Document cost-history limitation for future changes. |
| Analytical grain | Count distinct order IDs; use natural customer IDs for customer-level metrics. Geography uses point-in-time customer country; return/cancellation rates use distinct orders within category; use a reproducible reporting cutoff and shared revenue eligibility rules. |
| DQ and audit | Execute SQL DQ checks through Python; persist each check result and run identifier, including failures/errors and any skipped checks. Critical failures stop the run with a nonzero exit status. Preserve failure audit records independently of any rolled-back transformation transaction. pytest remains independent. |

## 4. Risks
| Risk | Impact | Mitigation |
|---|---|---|
| 15-hour budget and only three hours on Day 3 | High | Begin analytical SQL on Day 2, update documents throughout, preserve submission time, drop optional work before mandatory scope. |
| Optional tooling or SCD2 complexity | High | After dbt failed at runtime, I chose ordered SQL scripts and deterministic historical models to protect the time budget for mandatory work. |
| Inconsistent source dates, signup dates, or orphan IDs | High | Profile both batches, define explicit effective-date and quarantine policies, verify against source evidence. |
| Duplicate records or stale order status after replay | High | Stable raw identities, deterministic latest-record logic, replay both batches including an old batch after the new one. |
| Wrong SCD2 joins or financial metrics | High | Check validity interval coverage/overlap, order-line uniqueness, status updates, consistent metric denominators and reconciliation. |
| DQ failure or incomplete audit evidence | High | Store results even on failure; stop with nonzero exit; test failure path and document model publication behaviour. |
| AI-generated errors or unreproducible setup | High | Review code, execute actual tests, verify counts locally, log accepted/rejected output and real time spent. |
| Secrets or generated data committed | High | Check ignore rules and staged diff before each commit. |

## 5. Task breakdown

Original estimates (15 hours total); these are not actual hours. The day labels are planning allocations, not evidence of when each task occurred.

| # | Task | Planned day | Estimate (h) | Final status |
|---|---|---:|---:|---|
| 1 | Assessment review, planning, setup and EDA | 1 | 3.50 | Complete |
| 2 | Planning documentation | 1 | 0.25 | Complete |
| 3 | dbt feasibility gate | 1 | 0.50 | Closed; SQL fallback |
| 4 | Raw schema, ingestion and audit | 1 | 1.25 | Complete |
| 5 | Raw verification and replay | 1 | 0.50 | Complete |
| 6 | Staging and quarantine | 2 | 1.25 | Complete |
| 7 | Customer, product and date dimensions | 2 | 1.25 | Complete |
| 8 | Fact modelling and incremental validation | 2 | 1.00 | Complete |
| 9 | Quality checks and pytest | 2 | 1.25 | Complete |
| 10 | CLI orchestration and error handling | 2 | 0.50 | Complete |
| 11 | Start analytical SQL | 2 | 0.75 | Complete |
| 12 | Complete and verify analytical SQL | 3 | 0.75 | Complete |
| 13 | Dashboard, filters and insights | 3 | 1.00 | Complete; insights consolidated |
| 14 | Final documentation and retrospective | 3 | 0.75 | Consolidated, awaiting my final review |
| 15 | Reviewer instructions and PR/email | 3 | 0.50 | Instructions verified against code and prior isolated execution; PR/email pending |
| | **Total planned** | | **15.00** | |

At the documentation review, I reported **12.00 hours** of completed work, including my earlier 3.50h, 4.00h and 6.00h checkpoints. I estimated another 0.50h for submission, bringing my projected total to **12.50 hours** (2.50h below the 15h cap). See my [Timesheet](TIMESHEET.md) for the retrospective daily allocations.

## Architecture

I used Python to load each file and coordinate the PostgreSQL 16 transformations. Each raw file commits independently. One downstream transaction covers completeness checks through publication.

```mermaid
graph TD
    S["Two batches of JSON and CSV files"] --> P["Python CLI and ingestion"]
    P --> R["PostgreSQL raw tables and source metadata"]
    R --> B["Check batch completeness"]
    B --> T["Staging views: parse, normalize and deduplicate"]
    T --> V["Validate records and resolve latest orders"]
    V --> Q["Quarantine current rejections and arrival evidence"]
    V --> D["Customer SCD2, product SCD1 and date dimensions"]
    D --> F["One fact row per accepted order item"]
    V --> F
    F --> C{"16 critical checks and 3 informational checks"}
    Q --> C
    C -->|Pass| M["Commit mart, quarantine and audit results"]
    C -->|Critical failure| X["Roll back downstream changes"]
    X --> A["Save failure evidence separately and exit nonzero"]
    M --> L["Ten analytical SQL queries"]
    M --> H["Metabase dashboard with two tabs"]
```

**Text version**

```text
Both batches (customer JSON plus product, order and order-item CSVs)
  -> Python CLI -> PostgreSQL raw tables (one commit per file)
  -> Check completeness and build staging views
  -> Parse, normalize, deduplicate and validate
     |-- Rejected records and arrival evidence -> Quarantine
     |-- Accepted records -> Customer SCD2, product SCD1, date
     |                    -> Order-item facts with dimension keys
     v
  19 quality checks on the proposed state
     |-- Pass -> Commit -> Ten SQL queries and two Metabase tabs
     |-- Critical failure -> Roll back -> Audit separately -> Exit nonzero
```

I kept raw ingestion separate so that successfully loaded files remain available for replay after a failed build. The pipeline also rolls back downstream changes if completeness or transformation fails. I ran PostgreSQL-backed pytest tests in an isolated database. See [Design Decisions](DESIGN_DECISIONS.md).

## 6. Retrospective

**Estimate versus actual** — I planned 15 hours and recorded cumulative checkpoints of 3.50h after planning, setup and EDA, 4.00h after dbt troubleshooting and documentation, 6.00h through quarantine and 12.00h at final documentation review. My projected 12.50h total included 0.50h for submission. I estimated the later activity and day splits retrospectively. Time spent troubleshooting dbt and revising documents prompted me to change my workflow.

**What went well:** Local profiling drove the temporal validity policies; deterministic keys and cumulative reconstruction simplified replay. I challenged the AI's raw key recommendation, chose the SQL fallback and verified actual database results. Both batch transitions, old and new replays, failure rollback, financial reconciliation and ten analytics queries were tested.

**What did not go well:** The dbt feasibility gate was not sufficiently strict; early AI troubleshooting suggestions failed. Repeated document updates and transferring implementation context added overhead. I reconstructed later time allocations from cumulative checkpoints rather than tracking every task separately. The B7 verification statement also blocked a replay; database activity evidence corrected the initial AI diagnosis and existing quality checks were reused. The initial dashboard filter recommendation overlooked explicit wording in the README; the Category filter corrected it.

**What I skipped:** dbt, Airflow, CI and optional extra business objects. I retained simple local SQL/Python orchestration rather than introducing additional environments or infrastructure.

**With two more days:** Test a wider range of source changes and timestamp conflicts; improve immutable-file enforcement and concurrency; consider true incremental downstream refresh and historical product costs; pin tested dependencies and persist Metabase application metadata. These are future improvements, not completed work.
