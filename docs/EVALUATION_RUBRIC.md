# Evaluation Rubric

Total: **100 points** + up to **10 bonus points**. Reviewers clone your branch, generate data with your seed, follow your `SOLUTION.md`, and run the pipeline for both batches.

| Score | Meaning |
|---|---|
| 80+ | Strong — ready for real project work with light guidance |
| 65–79 | Good — solid basics, some gaps |
| 50–64 | Fair — works partly, needs close mentoring |
| < 50 | Not ready yet |

---

## 1. Data modelling and transformation — 20 pts
| Pts | Criteria |
|---|---|
| 4 | Clear raw → staging → mart layers |
| 4 | Staging cleans types, dates, countries, casing, duplicates correctly |
| 5 | `dim_customer` SCD Type 2 is correct (versions, `valid_from/valid_to/is_current`, surrogate keys) |
| 4 | `fact_order_items` has the right grain, correct keys (point-in-time customer key) and business rules applied |
| 3 | `dim_date`, `dim_product` and the SCD1/SCD2 choice is justified |

## 2. Ingestion, incremental load and idempotency — 15 pts
| Pts | Criteria |
|---|---|
| 4 | All 4 sources loaded to raw with audit columns; JSON flattened |
| 4 | Re-running the same batch gives the same result (no duplicates) |
| 5 | `batch_02` handled correctly: new + late orders, status updates (latest wins), price and customer changes |
| 2 | Run audit table with row counts and status |

## 3. Data quality and testing — 15 pts
| Pts | Criteria |
|---|---|
| 5 | ≥ 8 meaningful DQ checks, results stored, critical failures stop the run |
| 4 | Bad rows go to a quarantine table with a reason |
| 4 | ≥ 6 pytest tests that test real logic and pass |
| 2 | Raw-to-mart reconciliation (counts or totals) |

## 4. Analytical SQL — 15 pts
| Pts | Criteria |
|---|---|
| 8 | All 10 questions answered correctly (cancelled/returned rules respected) |
| 4 | Good use of CTEs, window functions, readable formatting |
| 3 | Assumptions written in each file; Q10 uses SCD2 point-in-time logic |

## 5. Dashboard and insights — 10 pts
| Pts | Criteria |
|---|---|
| 5 | 2 pages, ≥ 6 relevant visuals, built on mart tables, at least one filter |
| 2 | Clean, readable, correct numbers (match the SQL) |
| 3 | 3–5 real business insights in `INSIGHTS.md` |

## 6. Documentation and project life cycle — 10 pts
| Pts | Criteria |
|---|---|
| 3 | `PROJECT_PLAN.md` written first, with retrospective (estimate vs actual) |
| 2 | Architecture diagram + `DESIGN_DECISIONS.md` with real trade-offs |
| 2 | `DATA_DICTIONARY.md` and `DATA_QUALITY_REPORT.md` complete |
| 3 | Git hygiene: small meaningful commits over 3 days, clean PR, no secrets/raw data |

## 7. AI usage effectiveness — 10 pts
| Pts | Criteria |
|---|---|
| 3 | `AI_USAGE.md` is honest and specific (tools, prompts, outcome) |
| 3 | Evidence of verification and of catching/fixing AI mistakes |
| 2 | AI used for the right things, with good context in prompts |
| 2 | Candidate can explain any part of the code in the walkthrough |

## 8. Code quality and operations — 5 pts
| Pts | Criteria |
|---|---|
| 2 | One-command pipeline run, config via `.env`, no hard-coded secrets |
| 2 | Logging and error handling |
| 1 | Readable code structure, `requirements.txt` works |

## Bonus — up to +10
Docker Compose for the full stack, GitHub Actions CI (tests + lint), orchestrator (Prefect/Airflow/Dagster), dbt with tests, performance thinking (indexes, partitioning), or anything else that shows strong engineering.

## Penalties
- Over 15 hours on the timesheet without explanation: −5
- Raw data, `.env` or passwords committed: −5
- Pushing to `main` or to another candidate's branch: −10
- Work copied from another candidate: disqualification

## Walkthrough (after submission, 20–30 min)
1. Demo: run batch 1 and batch 2 from a clean database (5 min)
2. Explain the design and one hard decision (5 min)
3. Live change, e.g. "add a new DQ check" or "change a business rule" (10 min — AI allowed)
4. Questions on code and AI usage (5–10 min)
