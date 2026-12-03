# ipdma-reproducible: one-stage and two-stage IPD meta-analysis in the browser, checked against R

Validation archive for the IPD Meta-Analysis Pro web page (`IPD-Meta-Pro/ipd-meta-pro.html` in the
allmeta repository). The page's own engine is run in Node, loading the page's scripts in page order,
on a simulated individual-participant-data corpus, and every number is compared with R.

## One command

```
Rscript --no-environ R/validate.R            # from this folder; add --no-oracle to reuse refs/oracle.json
```

It rebuilds the R reference, scores the captured pages, runs five planted defects, compares the gate
counts with `expected/paper_values.json` and exits non-zero on any discrepancy. `--recapture` also
re-runs the Node captures and requires byte-identical output. Version checks fail closed
(R 4.6.0, metafor 5.2-1, lme4 2.0-6, survival 3.8-6, jsonlite 2.0.0, Matrix 1.7-5); Node 24 for captures.

## Result (pre-registered gate, `PREREG.md`)

| page | numeric checks | specification checks |
|---|---|---|
| original (allmeta 93870db) | 1790/3754 | 0/17 |
| corrected (local branch f1000/p60-ipdma, 39e56f2) | 3754/3754 | 17/17 |
| earlier standalone release (ipd-meta-analysis-pro 5c783ae) | 39/3754 | 0/17 |

Oracle self-checks (independent of the page): 80/80. Planted defects rejected: 5/5. An intermediate
fix commit (c90874e) scored 3711/3754 and 17/17. The 1964 original failures trace to ten root causes
(`results/failure_attribution.csv`); the largest is the two-stage binary log-odds ratio adding 0.5 to
every cell of every study (1104 checks). The earlier standalone release loads a module file that its
repository does not contain, so its Run Analysis handler throws.

## Contents

| path | what |
|---|---|
| `PREREG.md` | pre-registration (committed before any comparison) and amendments A1-A5 |
| `app/original`, `app/fixed`, `app/legacy` | page snapshots (git blob bytes, e-mail strings removed); `app/SOURCE_SHA256` |
| `app/fix.patch` | diff of the corrected page and its regression tests against the original commit |
| `tools/apply_fixes.py` | reproduces the corrected page from the original byte for byte |
| `tools/redact_emails.py` | removes e-mail-shaped strings (vendored licence comments, one placeholder) |
| `corpus/corpus.json`, `R/build_corpus.R` | simulated IPD corpus (seeded) |
| `harness/` | Node loader for the page's scripts and the capture driver |
| `captured/` | raw page numbers (original, fixed, legacy) |
| `R/oracle.R`, `R/pql.R`, `refs/oracle.json` | R reference (metafor, survival, lme4, independent PQL) |
| `R/compare.R`, `R/validate.R` | scoring and the one-command gate |
| `R/attribution.R`, `R/paper_values.R` | failure attribution; headline numbers with their source files |
| `results/` | per-check tables, summaries, gate counts, history of the intermediate fix |
| `tests_app/` | the regression tests added to the app (22 checks) and their output on each page |
| `SUBMISSION_HISTORY.md` | what the repositories show about earlier manuscript drafts |
| `verify_archive.py`, `MANIFEST.sha256` | inventory check (hashes, no local paths, no e-mail addresses) |

## Scope and limits

* Covered: two-stage pooling of binary (log-OR), continuous (mean difference) and time-to-event
  (Cox log-HR) per-study estimates under FE, DL, REML, PM, ML, SJ and HE, with and without HKSJ, with
  prediction intervals (t, k - 1 df); one-stage linear mixed model (random intercept and treatment
  slope, maximum likelihood) and one-stage logistic model by penalised quasi-likelihood.
* Not covered: one-stage time-to-event (shared frailty), Bayesian, network, imputation and other
  add-on modules; plots, exports and report text other than the two specification checks.
* The one-stage binary reference is the PQL estimator the page implements; `glmer` (Laplace and
  20-point quadrature) differs from it by up to 0.0031 on the log-OR scale (descriptive, not gated).
* The corpus is simulated. No real IPD is used: no dataset with a confirmed CC BY (or equivalent
  open) licence was available without a download.
* The page's `dev/build.py` does not reproduce the shipped page, so the fixes patch the shipped page.
* The shipped page embeds four absolute file paths of the build machine (its "HTML apps" folder) in its embedded
  validation manifest; they are kept in the snapshots (which must stay byte-faithful) and are not fixed
  here. `verify_archive.py` therefore exempts `app/` from its local-path check.
* Everything here is local: nothing has been pushed, released or deposited. `CITATION.cff` and
  `.zenodo.json` carry `<RELEASE>` placeholders.
