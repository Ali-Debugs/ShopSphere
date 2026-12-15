# Design Decisions

## ADR-001: Choice of database
- **Context:** Free local relational warehouse for two small batches.
- **Options considered:** PostgreSQL / MySQL / SQL Server.
- **Decision:** PostgreSQL 16 using provided Docker Compose on macOS.
- **Why:** Familiar environment, analytical SQL and existing starter configuration.
- **Consequences / trade-offs:** Local container management; no distributed infrastructure needed.

## ADR-002: SCD type for dim_product
- **Context:** Catalogue list prices change; costs are needed for margins.
- **Options considered:** SCD1 / SCD2.
- **Decision:** SCD1 planned.
- **Why:** Local profiling shows 25 existing products received with zero cost changes; order items carry transaction prices.
- **Consequences / trade-offs:** Catalogue price history not represented in mart; preserve transaction price and applicable cost in facts. Future changing costs require historical handling.

## ADR-003: How incremental loads and idempotency work
- **Context:** Two batches include duplicates, late orders and updates without new lines.
- **Options considered:** Fully incremental models / incremental landing with deterministic cumulative transformations.
- **Decision:** Stable raw batch/file/row identity; latest source ingestion wins; recompute small downstream models from accumulated history.
- **Why:** 80 existing order IDs and 60 late historical orders identified; cumulative modelling avoids missing updates to old fact lines.
- **Consequences / trade-offs:** More transformation work per run, but simpler correctness. Verify old-batch replay, stable SCD2 keys and no future-batch leakage; quarantine unresolved timestamp conflicts.

## ADR-004: How ambiguous dates are parsed
- **Context:** Mixed source conventions and intentionally future-dated orders.
- **Options considered:** Automatic inference / explicit generator-defined formats; system-clock cutoff / source ingestion cutoff.
- **Decision:** Explicit parsing, UTC for naive timestamps, date-only values at midnight; quarantine event timestamps later than source ingestion.
- **Why:** Local parser found zero unparseable dates and 33/1 future orders; reproducible business-time validation.
- **Consequences / trade-offs:** New source formats require explicit handling. Source ingestion must follow the business event.

## ADR-005: Dashboard tool
- **Context:** Free local dashboard with two pages and a filter.
- **Options considered:** Metabase / alternative BI tools listed in brief.
- **Decision:** Metabase using provided Compose setup.
- **Why:** Existing infrastructure and direct PostgreSQL access.
- **Consequences / trade-offs:** Dashboard persistence and export capabilities must be verified.

## ADR-006: Customer historical validity and quarantine recovery
- **Context:** 4,987 initial pre-signup orders represent 31.88% of exploratory eligible revenue. All 55 initial orphan orders now match customers introduced later but predate their signup.
- **Options considered:** Reject all pre-signup orders / extend initial snapshot coverage; automatic orphan recovery / temporal revalidation.
- **Decision:** Candidate approved initial SCD2 validity starting 2024-01-01 for batch_01 customers; preserve signup date. New batch_02 customers start at signup. Later customer versions use source updated_at. Quarantine unresolved keys, revalidate before recovery, retain all 55 initial orphan rejections based on observed temporal failures.
- **Why:** Initial generator creates signup and order dates independently. Preserve initial analytical coverage while preventing unsupported later identity attribution.
- **Consequences / trade-offs:** Initial historical attributes are assumed, not proven. This is an asymmetric synthetic-data policy; report anomalies, avoid rewriting signup dates and verify point-in-time joins.

## ADR-007: Transformation and orchestration framework
- **Context:** dbt was initially conditional on a 30-minute feasibility gate. Project Python 3.14.6 passed package metadata checks but dbt failed at runtime in its mashumaro dependency after stable-version attempts. PostgreSQL connection, sample model and test through dbt were not verified.
- **Options considered:** Continue troubleshooting dbt or change Python environment / plain PostgreSQL SQL + Python / Airflow.
- **Decision:** Accepted — use modular PostgreSQL SQL for transformations and DQ checks, executed in explicit dependency order by a Python CLI. Drop dbt and Airflow for this assessment.
- **Why:** The candidate chose to protect the mandatory deliverables and 15-hour effort cap rather than spend more time on optional tooling. The brief permits plain SQL.
- **Consequences / trade-offs:** Dependency order, SQL test execution and audit persistence must be implemented explicitly. Retain incremental raw ingestion, deterministic cumulative transformations, eight or more automated DQ checks with persisted results, critical failure handling, and six or more passing pytest tests. Do not add dbt to project requirements. Retain existing local environment; verify starter dependencies still work before implementation. No model or test success is claimed yet.

## ADR-008: Revenue eligibility
- **Context:** Brief excludes cancelled and reports returns separately; shipped/pending treatment unspecified.
- **Options considered:** Delivered only / delivered plus shipped.
- **Decision:** Planned conservative delivered-only sales metrics; preserve all otherwise valid statuses and discounted line value; report returns separately.
- **Why:** No supplied policy confirming recognition at shipment.
- **Consequences / trade-offs:** Shipped orders excluded from recognized sales; consistent filters and denominators required across SQL/dashboard. Candidate to review this business assumption before implementation.
