# Project Plan

> Initial plan prepared before implementation; final status and retrospective updated after verification. Original task estimates retained.

**Candidate:** Ali Jabbar  
**Seed:** 101  
**Branch:** `submission/ali-jabbar`  
**Status:** Pipeline, modelling, quality, analytics and dashboard implemented and verified through local execution. Final documentation consolidated using verified runtime, mart metadata and dashboard SQL. Final candidate review and submission remain open.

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

These are project-specific policies, not additional requirements imposed by the brief. Local seed-101 profiling supports the decisions below; the candidate approved the future-date, orphan-recovery and customer-validity rules. The final policies below reflect the implemented design. The source generator and original README will remain unchanged.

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
| Optional tooling or SCD2 complexity | High | dbt feasibility failed; approved SQL fallback. Use ordered SQL scripts and deterministic historical models. Prioritize mandatory work. |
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
| 14 | Final documentation and retrospective | 3 | 0.75 | Consolidated; candidate review pending |
| 15 | Reviewer instructions and PR/email | 3 | 0.50 | Instructions verified against code and prior isolated execution; PR/email pending |
| | **Total planned** | | **15.00** | |

The candidate reported **12.00 hours** of completed work at final documentation review, including the earlier 3.50h, 4.00h and 6.00h checkpoints. With an estimated 0.50h for final submission, the projected total is **12.50 hours** (2.50h below the 15h cap). The reconstructed activity/day allocations are in [Timesheet](TIMESHEET.md).

## Architecture

```mermaid
flowchart TD
    S["Both batches: customer JSON, product CSV, order CSV, item CSV"] --> P["Python ingestion: flatten JSON, source identity, audit"]
    subgraph DB["PostgreSQL 16 in Docker"]
        R["Raw: source values + metadata"] --> T["Staging views: type, normalize, deduplicate"]
        T --> V["Cumulative validation and latest-record resolution"]
        V --> Q["Quarantine: current + arrival evidence"]
        V --> M["Mart: customer SCD2, product SCD1, date, order-line fact"]
        M --> D["19 quality checks: 16 critical, 3 informational"]
        D --> A["Persist audit and quality outcomes"]
    end
    P --> R
    M --> SQL["Ten analytical SQL queries"]
    M --> BI["Metabase: two tabs, ten visuals, Channel and Category filters"]
```

The Python CLI ingests each file in its own transaction. After batch completeness validation, staging, quarantine, dimension/fact refresh and quality checks run in a coordinated transaction. A critical failure rolls back downstream changes, records available failure evidence separately and exits nonzero. Successful raw ingestion remains available for replay. PostgreSQL-backed pytest uses an isolated database. See [Design Decisions](DESIGN_DECISIONS.md).

## 6. Retrospective

**Estimate versus actual:** The initial plan allocated 15 hours. Confirmed checkpoints were 3.50h after planning/setup/EDA, 4.00h after dbt feasibility and documentation, and 6.00h through quarantine. The candidate subsequently reported 12.00h completed, with an estimated 0.50h for final submission. The projected final effort is 12.50h versus the original 15h plan (2.50h under budget if the estimate holds); later activity and day splits are retrospective estimates. Time was spent on unsuccessful optional dbt troubleshooting and repetitive documentation, prompting a change in workflow.

**What went well:** Local profiling drove the temporal validity policies; deterministic keys and cumulative reconstruction simplified replay. I challenged the AI's raw key recommendation, chose the SQL fallback and verified actual database results. Both batch transitions, old and new replays, failure rollback, financial reconciliation and ten analytics queries were tested.

**What did not go well:** The dbt feasibility gate was not sufficiently strict; early AI troubleshooting suggestions failed. Repeated document updates and transferring implementation context added overhead. I reconstructed later time allocations from cumulative checkpoints rather than tracking every task separately. The B7 verification statement also blocked a replay; database activity evidence corrected the initial AI diagnosis and existing quality checks were reused. The initial dashboard filter recommendation overlooked explicit wording in the README; the Category filter corrected it.

**What I skipped:** dbt, Airflow, CI and optional extra business objects. I retained simple local SQL/Python orchestration rather than introducing additional environments or infrastructure.

**With two more days:** Test a wider range of source changes and timestamp conflicts; improve immutable-file enforcement and concurrency; consider true incremental downstream refresh and historical product costs; pin tested dependencies and persist Metabase application metadata. These are future improvements, not completed work.
