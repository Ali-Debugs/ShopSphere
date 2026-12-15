# Project Plan

> Write sections 1–5 **before** you start coding. Fill section 6 at the end.

**Candidate:** Ali Jabbar  
**Seed:** 101  
**Branch:** `submission/ali-jabbar`  
**Status:** Planning, environment setup, EDA and raw ingestion implementation complete. Both batches ingested and replayed successfully; all 54,129 source records reconciled with PostgreSQL, with 16 successful file-level audit steps. SQL fallback adopted. Raw ingestion documentation and commit pending confirmation; staging and dimensional modelling pending.

## 1. Requirements

### Functional requirements

- Consolidate the CRM customer JSON, product catalogue, orders and order items from both batches into a trusted analytics database.
- Ingest using Python, flatten nested addresses, preserve original source values and required audit metadata, and make batch replay idempotent.
- Clean and deduplicate staging data; quarantine invalid records with reasons; record execution details and row counts in `pipeline_runs`.
- Build `dim_customer` (SCD2), `dim_product` (SCD1 or SCD2), `dim_date`, and `fact_order_items` at order-line grain with point-in-time customer keys and correct transaction values.
- Process new orders, late-arriving orders, latest order status, product changes and customer history without double counting.
- Apply the specified revenue and gross margin formulas; exclude shipping and cancelled sales from revenue and report returns separately.
- Execute at least eight automated DQ checks with persisted results, critical failure handling and raw-to-mart reconciliation; pass at least six pytest transformation tests.
- Provide ten separate analytical SQL files with assumptions; build two mart-based dashboard pages, at least six visuals and one filter; document three to five evidence-based insights.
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

These are project-specific policies, not additional requirements imposed by the brief. Local seed-101 profiling supports the decisions below; the candidate approved the future-date, orphan-recovery and customer-validity rules. Other implementation choices are planned defaults, subject to verification. The source generator and original README will remain unchanged.

| Area | Proposed assumption / decision |
|---|---|
| Stack | macOS, Docker Compose (PostgreSQL 16 and Metabase), Python virtual environment, Python CLI, pytest; modular PostgreSQL SQL for staging and mart transformations and DQ checks, executed in dependency order by Python. dbt was dropped after unsuccessful runtime feasibility checks to protect the time budget (ADR-007). |
| Processing | ELT. Incrementally ingest raw files using stable batch/file/row identity, preserving genuine source duplicates. Build deterministic staging and mart models over accumulated raw history initially; avoid unnecessary incremental model complexity. |
| Source dates | Explicit generator-defined formats: day-first slash timestamps, month-first hyphen dates, year-first ISO and slash dates. Date-only values use midnight; naive timestamps use UTC. Reject unparseable values. |
| Future dates | Compare parsed order timestamp with source `ingested_at`, not system clock or pipeline `_loaded_at`; quarantine violations (33 and 1 unique orders in local profiling). This assumes source ingestion follows the order event. |
| Currency | Normalize USD casing; no FX conversion for this dataset, subject to profiling confirmation. |
| Revenue | Proposed delivered-only recognized sales; pending and shipped retained but excluded from recognized revenue. Cancelled excluded and returned reported separately as positive lost sales value. Retain discounted line value and cost for valid lines, and apply shared status-aware measures to analytics. |
| Nulls | Keep optional missing values NULL; normalize blank discount codes to no-code; quarantine missing required keys or financial inputs that cannot be established. Preserve marketing consent unknown separately from false. |
| Deduplication | Remove exact/normalized duplicates as appropriate; latest source `ingested_at` wins for orders. If conflicting latest records share a timestamp, quarantine the unresolved conflict rather than guess. |
| Unknown references | Quarantine unresolved references at batch arrival and dependent order lines. Revalidate referential and temporal validity before recovery; later key existence alone is insufficient. All 55 initial orphan orders match customers in batch_02 but precede signup, so retain their rejection. Preserve original rejection evidence on replay. |
| Initial customer validity | For batch_01 customers, set initial validity to 2024-01-01 (start of order history). Preserve actual signup dates and flag pre-signup anomalies: 4,987 initial orders, with $3,122,112.26 (31.88%) of otherwise eligible exploratory revenue affected. This is an explicit historical coverage assumption, not proof of historical attributes. For new batch_02 customers, initial validity starts at actual signup; quarantine orders before that date (15 batch_02 source orders identified). |
| Customer SCD2 | Derive versions from normalized address/segment changes; later versions effective at source `updated_at`. Use stable surrogate keys and half-open validity intervals; no duplicate versions on replay. |
| Product SCD | Planned Type 1: 25 existing product IDs received in batch_02 with zero observed cost changes; preserve order-item unit price and applicable cost in fact. Document cost-history limitation for future changes. |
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

The candidate reported 3.50 hours for planning, environment setup and EDA, followed by 0.50 hours of combined dbt troubleshooting and documentation on 15 Dec 2026. Raw ingestion and verification were performed on 15 Dec 2026, but their durations were not separately tracked. The original task estimates below are retained as planning estimates, not actual durations.

| # | Task | Day | Estimate (h) | Actual (h) | Status |
|---|---|---|---:|---|---|
| 1 | Assessment review, planning, setup and EDA | 1 | 3.50 | 3.50 | Complete; combined effort |
| 2 | Finalize planning documents, review and commit | 1 | 0.25 | Included in combined 0.50h for tasks 2–3; split unknown | SQL fallback documentation prepared; commit not confirmed |
| 3 | dbt feasibility gate (closed; SQL fallback selected) | 1 | 0.50 | Included in tasks 2–3 combined effort | Closed — unsuccessful; SQL fallback adopted |
| 4 | Raw schemas, Python ingestion and audit | 1 | 1.25 | Not separately tracked | Complete; both batches loaded |
| 5 | Verify raw counts and replay, update docs | 1 | 0.50 | Not separately tracked | Replay and reconciliation passed; documentation and commit pending confirmation |
| 6 | Staging, normalization and quarantine | 2 | 1.25 | | Pending |
| 7 | Customer SCD2, product and date dimensions | 2 | 1.25 | | Pending |
| 8 | Fact modelling, financial rules and incremental validation | 2 | 1.00 | | Pending |
| 9 | DQ checks, persisted results, reconciliation and pytest | 2 | 1.25 | | Pending; failure-path testing included |
| 10 | CLI orchestration and error handling | 2 | 0.50 | | Partial — raw ingestion CLI verified; transformation and DQ orchestration pending |
| 11 | Start analytical SQL and update model documentation | 2 | 0.75 | | Pending |
| 12 | Complete and verify analytical SQL | 3 | 0.75 | | Pending |
| 13 | Dashboard, filter, screenshots and insights | 3 | 1.00 | | Pending |
| 14 | Final documentation and retrospective | 3 | 0.75 | | Pending |
| 15 | Clean-run verification, checklist and PR/email | 3 | 0.50 | | Pending |
| | **Total** | | **15.00** | **4.00 confirmed + untracked raw effort** | **Actual remaining budget not yet established** |

### Budget checkpoint — 15 Dec 2026

- Original allocation: Day 1 6h, Day 2 6h, Day 3 3h.
- Confirmed cumulative effort before raw ingestion: 4.00h (3.50h baseline + 0.50h combined dbt troubleshooting and documentation, counted once).
- Raw ingestion and verification effort: not separately tracked; additional actual effort unknown.
- Remaining budget: at most 11.00h, less the untracked effort. Do not treat 11.00h as the current confirmed remaining time.
- Resume cumulative time tracking, reconcile the untracked interval from actual records or an honestly labelled estimate if available, and stop at the 15-hour cap. Keep optional work out of scope while mandatory work remains.

## Architecture

The approved solution follows ELT. Python runs in the local virtual environment and executes modular PostgreSQL SQL scripts in explicit dependency order. PostgreSQL and Metabase run in Docker Compose. No dbt or Airflow dependency is required.

### Data flow

```mermaid
flowchart TD
    S["Source files: batch_01 and batch_02<br/>customers.json, products.csv,<br/>orders.csv, order_items.csv"]
    P["Python ingestion<br/>Flatten JSON, load once, add audit metadata"]
    S --> P

    subgraph PG["PostgreSQL 16 (Docker)"]
        direction TD
        R["RAW<br/>Source values and batch history"]
        T["STAGING<br/>Clean, type, deduplicate and validate"]
        M["MART — Star schema<br/>dim_customer (SCD2), dim_product (SCD1)<br/>dim_date, fact_order_items"]
        Q["QUARANTINE<br/>Rejected records and reasons"]
        R -->|PostgreSQL SQL| T
        T -->|PostgreSQL SQL| M
        T -->|Invalid records| Q
    end

    P --> R
    M --> SQL["10 analytical SQL queries"]
    M --> BI["Metabase (Docker)<br/>Two dashboard pages"]
```

### Execution and quality control

```mermaid
flowchart TD
    CLI["Python CLI: one command per batch"] --> I["Ingest raw batch and log step"]
    I --> B["Execute ordered staging and mart SQL"]
    B --> D["Run automated DQ checks"]
    D --> R["Persist results in PostgreSQL<br/>pipeline_runs and DQ results"]
    R --> C{"Critical failure?"}
    C -->|Yes| F["Stop; exit nonzero"]
    C -->|No| S["Record success"]
```

Python controls the execution and failure handling, including failures during ingestion or model building. Python executes SQL in dependency order and runs DQ checks. Persist audit and DQ results even on failure, using an independent audit transaction where needed. Aim to roll back invalid staging/mart changes on critical failures; verify transaction behaviour during implementation. pytest independently verifies transformation behaviour. Both batches and replay are verified before the mart is used for final reporting.

## 6. Retrospective (fill at the end)
- Estimate vs actual and why they differ:
- What went well:
- What did not go well:
- What I skipped because of the time box:
- What I would do next with 2 more days:
