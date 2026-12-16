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
- **Decision:** SCD1 implemented.
- **Why:** Local profiling shows 25 existing products received with zero cost changes; order items carry transaction prices.
- **Consequences / trade-offs:** Catalogue price history not represented in mart; preserve transaction price and applicable cost in facts. Future changing costs require historical handling.

## ADR-003: How incremental loads and idempotency work
- **Context:** Two batches include duplicates, late orders and updates without new lines.
- **Options considered:** Fully incremental models / incremental landing with deterministic cumulative transformations.
- **Decision:** Stable raw batch/file/row identity; latest source ingestion wins; recompute small downstream models from accumulated history.
- **Why:** 80 existing order IDs and 60 late historical orders identified; cumulative modelling avoids missing updates to old fact lines.
- **Consequences / trade-offs:** More transformation work per run, but simpler correctness. Both replays and stable SCD2 keys were verified; unresolved timestamp conflicts are quarantined.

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
- **Consequences / trade-offs:** Both tabs have PNG and PDF exports. Final inspection confirmed no Metabase storage mounts; manual recreation is documented in SOLUTION.md. All ten saved SQL questions were compared with the documented definitions and matched. Editable serialization availability was not established.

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
- **Consequences / trade-offs:** Dependency order, SQL test execution and audit persistence must be implemented explicitly. Retain incremental raw ingestion, deterministic cumulative transformations, eight or more automated DQ checks with persisted results, critical failure handling, and six or more passing pytest tests. Do not add dbt to project requirements. Retain existing local environment; verify starter dependencies still work before implementation. The SQL fallback was subsequently verified through both batches, replays and isolated tests.

## ADR-008: Revenue eligibility
- **Context:** Brief excludes cancelled and reports returns separately; shipped/pending treatment unspecified.
- **Options considered:** Delivered only / delivered plus shipped.
- **Decision:** Conservative delivered-only sales metrics; preserve all otherwise valid statuses and discounted line value; report returns separately.
- **Why:** No supplied policy confirming recognition at shipment.
- **Consequences / trade-offs:** Shipped orders excluded from recognized sales (approximately $1.96M of preserved net transaction value); consistent filters and denominators required across SQL/dashboard. The all-status net line value and costs remain available for alternative recognition policies. Candidate approved this assumption before fact implementation.

## ADR-009: Raw source identity and staging views
- **Options:** Business-key primary keys vs source-record identity; physical staging tables vs views.
- **Decision:** Raw identity is `(_batch_id, _source_file, _source_row_number)`. Preserve source values as text, flatten JSON address fields, attach load metadata and deduplicate normalized observations in views within each batch.
- **Why:** Business keys would discard legitimate duplicate observations or updates before validation. Views avoid duplicate storage at this scale.
- **Trade-offs:** Requires immutable source files for the same batch/file identity. Views recompute on query. New source conventions require explicit parsing rules.

## ADR-010: Validation and quarantine
- **Options:** Discard invalid rows, repair by inference, or quarantine and revalidate cumulative source history.
- **Decision:** Latest order header by source `ingested_at` wins before validation. Conflicting latest timestamps fail closed; invalid customer observations can block that customer's history conservatively. Keep current and arrival-time evidence, lineage and multiple rejection reasons. Reject dependent lines of invalid orders.
- **Why:** Avoid reviving stale statuses or attributing orders to unsupported entities. Keep rejected inputs auditable.
- **Trade-offs:** Conservative rejection may omit otherwise recoverable history; arrival-time evidence for later lines is a potential edge case, not a confirmed seed-101 failure.

## ADR-011: Dimensional keys and coordinated refresh
- **Options:** Sequential keys vs deterministic UUIDs; independently refresh dimensions vs coordinated refresh.
- **Decision:** Customer key from natural ID and effective start, product key from natural ID; customer SCD2 tracks city, country, postal code and segment with half-open intervals. Date uses integer YYYYMMDD. Refresh all four mart tables together using explicit truncation (no CASCADE) and rebuild the fact at accepted line grain. Point-in-time customer join uses `valid_from <= order_ts < valid_to` or open-ended current version.
- **Why:** Stable attribution across cumulative replay; preserve earlier fact lines when only a header changes. Exclude unnecessary personal fields from mart.
- **Trade-offs:** Downstream full reconstruction, not incremental merges; locks can block concurrent queries. Product SCD1 may restate historical margins if cost changes. No such cost change was observed in seed 101.

## ADR-012: Quality enforcement and isolation
- **Options:** Report-only checks vs fail-and-rollback; primary database tests vs isolated fixtures.
- **Decision:** File-level raw transactions; one repeatable-read downstream transaction with critical quality checks before commit. Persist failure outcomes independently after rollback and exit nonzero. Require explicitly configured local isolated pytest DB with no existing project schemas.
- **Why:** Prevent publication of invalid transformations, keep diagnostic evidence and protect the primary database. Checks use data reconciliation rather than hard-coded fixture counts; freshness is source-relative.
- **Trade-offs:** Loss of database connectivity may prevent failure evidence from being persisted. Tests do not substitute for source-specific transition verification.

## ADR-013: Analytical grain and dashboard reproducibility
- **Decision:** Delivered-only sales and purchasing behaviour; natural customer identity across versions; distinct orders for order metrics; category-specific all-status denominators for returns/cancellations. Weighted margin uses total recognized margin divided by total recognized revenue. Cohorts distinguish unobserved periods from observed zero using latest accepted header ingestion as a coverage proxy; RFM uses deterministic customer-ID tie-breaking and the day after latest accepted fact order as reference. Q10 uses historical customer keys, assuming one subsequent update per existing customer in the supplied generator.
- **Why:** Consistent definitions across analytics and dashboard; avoid order-line fanout and unsupported comparisons.
- **Trade-offs:** Coverage proxy does not prove complete source capture; RFM ties can split equally valued customers. Unequal pre/post transition periods prevent causal spending comparisons. Category and Channel filters are scoped to applicable dashboard questions; cohort/RFM denominators remain unchanged. Metabase manual recreation is documented rather than adding extra infrastructure.
