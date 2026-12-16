# AI Usage Log

Tools: ChatGPT (assessment interpretation, architecture discussion, debugging, SQL and documentation review); OpenAI Codex (repository-aware implementation and verification planning). Exact model/version was not consistently recorded. The time-saved column contains rounded retrospective estimates, not stopwatch measurements. They reflect likely manual research, drafting and debugging effort avoided; they are gross savings before review and rework. I used AI to assist implementation, not to replace local verification or final decisions.

## Significant uses

| Task / prompt summary | Tool | Accepted, changed or rejected and why | Verification / outcome | Time saved |
|---|---|---|---|---|
| Interpret brief, compare Docker/PostgreSQL, dbt and Python orchestration | ChatGPT | Accepted free local PostgreSQL and Python; dbt conditional | Compared with original README and local setup | ~15 min |
| Profile both batches, fix script errors, explain nulls, dates and references | ChatGPT | Ran locally instead of relying on assistant-derived counts; fixed loop coverage and undefined variable | Source counts and anomaly aggregates reconciled | ~25 min |
| Evaluate pre-signup orders, future dates and orphan recovery | ChatGPT | Approved source-ingestion cutoff, initial validity exception and temporal revalidation after reviewing impact | 4,987 initial pre-signup orders; 31.88% exploratory revenue; 55 former orphans before signup; 33/1 future orders | ~10 min |
| Prepare initial plan, risks, architecture and docs | ChatGPT | Accepted draft structure; later reduced repeated formatting and commits | Compared to supplied brief and templates | ~5 min |
| Diagnose dbt runtime errors | ChatGPT | Attempted suggested stable versions; rejected further troubleshooting/new Python environment and selected SQL fallback | Project Python 3.14.6; runtime `mashumaro.exceptions.UnserializableField` persisted despite pip check passing; no dbt model/test success | ~0 min |
| Implement raw ingestion and audit | ChatGPT | Challenged metadata PK vs business composite; accepted source identity to preserve observations | 54,129 raw rows, zero additional inserts on replays | ~25 min |
| Build typed staging and cumulative validation | ChatGPT | Accepted reusable parsing, normalized dedup, latest-header resolution and separate rejection scopes | 53,749 staged observations, 380 duplicates removed, 726 quarantine entries | ~25 min |
| Review repository and plan dimensions (MART-01) | Codex + ChatGPT | Approved deterministic UUIDs, null-safe tracked changes, half-open intervals; restricted implementation to one file and deferred unrelated changes | V01–V07 passed in local verification; 2,770 versions and stable keys | ~30 min |
| Design fact and coordinated refresh (MART-02) | Codex + ChatGPT | Approved delivered-only recognition, line grain, transactionally refresh four tables, historical attribution | 33,273 unique lines, zero reported key/formula/lineage errors, replay fingerprint stable; identified 43-header gap for investigation | ~25 min |
| Integrate quality checks, CLI and tests (QUALITY-01) | Codex + ChatGPT | Required isolated testing, source-relative freshness, persisted failure evidence and grouped verification | 16 critical + 3 informational checks; ten tests; both transitions/replays and controlled rollback passed; 43 absent headers explained | ~40 min |
| Plan and implement ten analytical SQL files | Codex + ChatGPT | Approved only ten files; reviewed denominators, SCD2, ranking, cohort cutoff, weighted margin and RFM direction | All queries executed; reconciled sales/returns, 83 segment changes; no reported calculation or duplicate errors | ~40 min |
| Guide manual Metabase setup, charts and filters | Codex + ChatGPT | Accepted two tabs/ten cards, scoped Channel and Category filters, preserved incomplete cohorts and partial-month warning | Manually configured, reconciled executive values and filtered results; committed PNG and PDF evidence | ~25 min |
| Final documentation and review | Codex + ChatGPT | Codex read-only repository report supplied schema, operational instructions and dashboard SQL; ChatGPT consolidated notes and templates without application edits | All 67 columns checked against live metadata; all ten saved dashboard queries matched; previous isolated transition and pytest results reused | ~35 min |

**Estimated gross savings: approximately 5 hours.** These are retrospective judgment-based estimates, not measured counterfactuals. Failed dbt work is assigned no savings. Review, correction and troubleshooting overhead reduce net savings; I have not quantified that separately.

## AI mistakes, corrections and my decisions

| Issue | How I caught or addressed it | Resolution |
|---|---|---|
| Preliminary pre-signup count of 5,042 did not match the local comparison | Challenged the result and ran local profiling | Use the verified 4,987 count only |
| Blanket recommendation to retain all orphan rejections | Asked for rationale and measured temporal impact | Revalidate references against validity; all 55 still rejected for actual temporal reasons |
| Recommended dbt Core 1.11 without sufficient Python compatibility verification; later 1.12.8 also failed | Executed project dbt locally; package check alone was insufficient | I proposed stopping optional troubleshooting and selected SQL/Python instead |
| Profiling integration initially checked only the final batch and later raised NameError | Ran scripts and reviewed output | Corrected integration and reran both batches; not all coding errors can be attributed to AI |
| Raw primary-key design initially not sufficiently explained | I questioned why metadata identity was preferable to business keys | Accepted after understanding source observation vs business grain |
| Repeated documentation replacement and commits added overhead | I identified the workflow cost | Adopted incremental notes, meaningful implementation commits and final consolidation |
| Scope reviews repeatedly restated the scoring rubric rather than architecture boundaries | I requested task-specific scope checks | Focused reviews on approved architecture, files and permissions |
| ChatGPT advised skipping Category filter because Channel already worked | Codex rechecked original README; I challenged the recommendation | Implemented Category filter as required compliance correction, not scope expansion |

### Verification-query incident: B7 and database locks

Codex suggested an expensive standalone reconciliation joining accepted headers, staging lines, quarantine and validated line views. It remained active for 12 minutes 16 seconds and blocked a pipeline replay on a relation lock. Codex initially suspected simultaneous pipeline executions. I supplied `pg_stat_activity` and audit evidence that showed one replay waiting on a separate verification statement. The diagnosis was corrected, I cancelled the identified blocking statement, and we abandoned the redundant B7 query in favour of the existing production quality checks. The exact execution-plan bottleneck was not established; the join to `staging.valid_order_items` was a suspected contributor, not a proven cause.

The replay resumed successfully. Existing checks reconciled 43 accepted headers with all lines rejected, zero headers with no source lines and zero unexplained omissions. Both replay fingerprints matched. No replacement standalone query or production change was needed. This taught me to inspect database waits before intervening and avoid redundant verification that recomputes expensive views.

## My development workflow and independent contributions

I ran the generator and local profiling, examined aggregate results, challenged temporal assumptions and approved the final policies. I independently proposed switching away from dbt and reducing repetitive documentation. I also chose the supervised hybrid workflow after six hours of cumulative work, when manual file handling and context transfers were becoming overhead. I requested strict permissions and scope checks: read-only plan, explicit implementation approval, restricted file edits, separate verification approval, candidate execution, review, and manual commits. I performed the Metabase configuration and retained responsibility for the final submission. I requested identity-level reconciliation, isolated tests without primary fallback, explicit failure/rollback evidence and stronger quality coverage. I approved excluding unnecessary personal attributes, the delivered-only policy, the initial historical coverage assumption and cohort observation boundaries after review. These were candidate approvals or requests, not claims that I independently authored every proposed solution. AI generated substantial code, SQL, verification plans and documentation drafts; these were not unaided implementation.

## Reflection

- I learned to compare AI output against the original requirements and actual database results, not just a plausible explanation.
- Local execution exposed tool-compatibility failures and profiling mistakes that package checks or static reviews did not catch.
- Choosing a simpler architecture protected the core deliverables instead of spending the time box on optional tooling.
- Grain, temporal validity and explicit metric denominators matter more than elaborate SQL or dashboard styling.
- A supervised repository-aware workflow reduced manual context handling; approval gates kept decisions and verification under my control.
- I estimate gross AI savings at about five hours, primarily from SQL drafting, verification scaffolding and documentation. This is a retrospective estimate; failed troubleshooting and review reduced the net benefit. In future I would record significant timings as work progresses.
