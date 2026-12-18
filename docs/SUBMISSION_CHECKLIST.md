# Submission Checklist

Checked items reflect local implementation evidence, final read-only verification and the consolidated documentation. Submission actions remain unchecked until performed. Review the final files before committing.

## Setup and git
- [x] Correct submission branch `submission/ali-jabbar` confirmed; original README and generator preserved relative to local main
- [ ] Confirm milestone commit history and that no changes were pushed to `main`
- [x] Prohibited tracked and historical paths: zero; six ignore-rule checks passed
- [ ] Review the contents of my final files for embedded secrets and unexpectedly large binaries (path checks alone cannot prove absence)
- [x] `requirements.txt` contains declared dependencies; installed versions confirmed and prior pipeline/tests passed

## Pipeline
- [x] `SOLUTION.md` provides prerequisites, setup, both batch commands, tests and dashboard reconstruction; commands checked against implementation and prior isolated execution
- [x] One command runs `batch_01`, one command runs `batch_02`
- [x] Running the same batch twice does not create duplicates
- [x] Raw, staging and mart layers exist
- [x] `dim_customer` is SCD Type 2; `dim_product`, `dim_date`, `fact_order_items` exist
- [x] Rejected rows are in a quarantine table with a reason
- [x] Pipeline run audit table is filled

## Quality
- [x] At least 8 automated data quality checks with persisted results; 16 critical and 3 informational checks
- [x] At least 6 pytest tests; ten passed in isolated testing

## Analytics
- [x] 10 SQL files in `sql/analytics/`, each with question + assumptions at the top
- [x] Dashboard: two tabs, ten visualizations, Channel and Category filters, four tracked screenshots/PDFs
- [x] All ten saved dashboard SQL definitions match reproduction instructions; both filter mappings confirmed
- [x] `docs/INSIGHTS.md` has five actionable findings

## Documentation
- [x] `PROJECT_PLAN.md` (including retrospective and architecture diagram)
- [x] `DESIGN_DECISIONS.md`
- [x] `DATA_DICTIONARY.md` (67 columns verified against live metadata)
- [x] `DATA_QUALITY_REPORT.md`
- [x] `AI_USAGE.md` (including concrete corrections and retrospective savings estimates)
- [x] `TIMESHEET.md` (12h reported; 12.5h projected including submission, daily/activity allocations reconstructed)

## Final
- [ ] Reconcile actual final submission effort with the estimate (15h cap)
- [ ] Review and commit only the intended documentation changes; ensure clean working tree
- [ ] Push submission branch and open PR to `main` using the template (do not merge)
- [ ] Send PR link by email before deadline

PDFs are visual evidence; editable serialization availability was not confirmed. Manual dashboard reconstruction is documented. No fresh-checkout rerun of the consolidated guide is claimed; prior isolated execution and final source/runtime verification support it.
