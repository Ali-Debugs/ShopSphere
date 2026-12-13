# Submission Checklist

Tick every box before you open your Pull Request.

## Setup and git
- [ ] I work on `submission/<firstname-lastname>` and have not pushed to `main`
- [ ] Commits are small, frequent and have clear messages
- [ ] No raw data, `.env`, passwords, `.venv` or large files are committed
- [ ] `requirements.txt` contains everything needed

## Pipeline
- [ ] `SOLUTION.md` explains how to run everything from zero
- [ ] One command runs `batch_01`, one command runs `batch_02`
- [ ] Running the same batch twice does not create duplicates
- [ ] Raw, staging and mart layers exist
- [ ] `dim_customer` is SCD Type 2; `dim_product`, `dim_date`, `fact_order_items` exist
- [ ] Rejected rows are in a quarantine table with a reason
- [ ] Pipeline run audit table is filled

## Quality
- [ ] At least 8 data quality checks, results stored in a table
- [ ] At least 6 pytest tests, and `pytest` passes

## Analytics
- [ ] 10 SQL files in `sql/analytics/`, each with question + assumptions at the top
- [ ] Dashboard: 2 pages, 6+ visuals, 1+ filter, screenshots in `dashboards/`
- [ ] `docs/INSIGHTS.md` has 3–5 findings

## Documentation
- [ ] `PROJECT_PLAN.md` (incl. retrospective)
- [ ] Architecture diagram
- [ ] `DESIGN_DECISIONS.md`
- [ ] `DATA_DICTIONARY.md`
- [ ] `DATA_QUALITY_REPORT.md`
- [ ] `AI_USAGE.md`
- [ ] `TIMESHEET.md` (total ≤ 15 hours)

## Final
- [ ] Pull Request opened to `main` using the template (not merged)
- [ ] PR link sent by email before the deadline
