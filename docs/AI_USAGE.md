# AI Usage Log

> Be honest and specific. Honest logs are rewarded. You must be able to explain everything in your repo.

## Tools used
| Tool | Version / plan | Used for |
|---|---|---|
| ChatGPT | Model/plan not recorded by candidate here | Assessment interpretation, design review, profiling assistance, debugging, documentation drafts |

## Log
### Entry 1
- **When / task:** Initial planning and stack selection.
- **Tool:** ChatGPT.
- **Prompt (or summary):** Explain the assessment and repository; compare naive vs practical plan, dbt vs SQL, Docker/PostgreSQL and Airflow vs Python.
- **What I got:** Proposed architecture, requirements, time plan and trade-offs.
- **Accepted / changed / rejected — and why:** Chose local PostgreSQL/Docker and Python orchestration as planned defaults; dbt conditional on feasibility. Challenged proposed business assumptions before accepting.
- **How I verified it:** Compared requirements with provided brief/repository; local environment setup reported complete; dbt not yet tested.
- **Time saved (estimate):** Not measured; candidate to estimate if supportable.

### Entry 2
- **When / task:** Local data profiling.
- **Tool:** ChatGPT.
- **Prompt (or summary):** Guide local profiling; interpret aggregate outputs; fix missing variable and indentation errors; provide consolidated script.
- **What I got:** pandas/JSON profiling and targeted validation code.
- **Accepted / changed / rejected — and why:** Ran generator and profiling locally instead of relying on assistant-side counts; consolidated loading and corrected batch loop coverage.
- **How I verified it:** Shared local aggregate counts for both batches, including duplicates, nulls, ranges, references, dates and cross-batch changes.
- **Time saved (estimate):** Not measured.

### Entry 3
- **When / task:** Temporal validity, orphan recovery and financial impact.
- **Tool:** ChatGPT.
- **Prompt (or summary):** Challenge future-date, orphan and pre-signup handling; explain principles and measure local impact.
- **What I got:** Explicit date parsing, cumulative reference checks, signup comparisons and exploratory financial impact calculation.
- **Accepted / changed / rejected — and why:** Approved source-ingestion cutoff, temporal revalidation of orphans, initial historical coverage exception and signup validity for new customers after examining local results.
- **How I verified it:** Local outputs: 33/1 future orders, 55 former orphans all before signup, 4,987 initial pre-signup orders and 31.88% affected exploratory revenue. These are not final mart results.
- **Time saved (estimate):** Not measured.

### Entry 4
- **When / task:** Planning documentation and scope review.
- **Tool:** ChatGPT.
- **Prompt (or summary):** Finalize project plan after EDA, review official scope again and record 3.5 hours spent.
- **What I got:** Draft plan, ADRs, DQ report, timesheet and AI log aligned with supplied templates.
- **Accepted / changed / rejected — and why:** Candidate review of these drafts pending.
- **How I verified it:** Assistant inspected supplied PDF, README, rubric and checklist; candidate to review local documents and confirm accuracy before commit.
- **Time saved (estimate):** Not measured.

### Entry 5
- **When / task:** dbt feasibility and SQL fallback.
- **Tool:** ChatGPT.
- **Prompt (or summary):** Diagnose incompatible dbt output and Python environment; assess whether continuing with dbt is worth the assessment time.
- **What I got:** Environment isolation checks; suggestions to install stable dbt 1.11, then 1.12.8, and finally consider a separate Python 3.12 environment.
- **Accepted / changed / rejected — and why:** Used the explicit project executable and attempted stable releases. Rejected further troubleshooting and a second environment to protect mandatory deliverables. Selected plain PostgreSQL SQL with Python orchestration.
- **How I verified it:** Local output showed global dbt and project dbt differed, the project Python was 3.14.6, pip check passed, but dbt failed with mashumaro.exceptions.UnserializableField after both stable-version attempts. No successful dbt connection/model/test was demonstrated. Python 3.12 alternative was proposed, not verified.
- **Time saved (estimate):** Not measured. Troubleshooting duration to be entered from actual timer.

### Entry 6
- **When / task:** Raw ingestion implementation.
- **Tool:** ChatGPT.
- **Prompt (or summary):** Design and implement idempotent
  raw ingestion with audit logging.
- **What I got:** SQL schema, Python source reader, bulk
  insertion logic and pipeline orchestration code.
- **Accepted / changed / rejected — and why:** Accepted TEXT
  columns and metadata-based composite keys to preserve
  source records and prevent replay duplicates.
- **How I verified it:** Executed both batches, replayed both
  batches and reconciled database counts and audit records.
  All 54,129 source records were preserved.
- **Time saved (estimate):** Not measured.

## Mistakes the AI made that I caught
| What the AI suggested | What was wrong | How I found it | What I did |
|---|---|---|---|
| Earlier preliminary pre-signup count of 5,042 | Not the verified count using our local comparison | Challenged external results; local profiling reported 4,987 | Use locally reproduced counts only |
| Retain all orphan rejections permanently | Too broad for genuine late-arriving dimensions | Asked for rationale and evidence | Adopt temporal revalidation; retain 55 rejected records based on actual results |

| Recommended dbt Core 1.11 without checking Python version | Runtime failed under Python 3.14 | Ran project dbt executable locally | Attempted compatible release; logged failure |
| Suggested upgrade to 1.12.8 would fix the issue | Same runtime exception persisted despite pip check passing | Reran dbt locally | Stopped optional tooling investigation and selected SQL fallback |

The profiling script also initially ran checks only for the final batch and later raised NameError; these integration errors were corrected and both batches rerun. Do not attribute all coding errors to AI without evidence.

## What I did without AI, and why
Candidate ran the generator and profiling locally and supplied aggregate evidence; final policy approvals were made by the candidate. Add other independently completed work as it occurs.

## Reflection (5–8 lines)
To complete at the end, based on actual experience. Review this draft for accuracy and add your own estimates and reflection.
