# Pre-registration: IPD-Meta-Pro web page, one-stage and two-stage IPD meta-analysis versus R

Committed before any comparison of page output with an R reference. Amendments made after results
are labelled A1, A2, ... below with their reason and whether they are **post hoc**; both the
pre-registered and the amended results are reported.

## 1. Target

* **Validated page:** `IPD-Meta-Pro/ipd-meta-pro.html` in github.com/mahmood726-cyber/allmeta at
  commit 93870dbcf0aa25e478868f9526d2cc7ed3c01be2 (last commit touching the path 6036f3b6c1fd404b6da7916460faa8b3ebaf56bc).
  Archived as `app/original/ipd-meta-pro.html` after `tools/redact_emails.py` (14 e-mail-shaped
  strings in vendored-library licence comments and one UI placeholder replaced; no executed
  statement changes). Source and archived SHA-256: `app/SOURCE_SHA256`.
* **Secondary (scored, not fixed):** the earlier standalone release `ipd-meta-pro.html` in
  github.com/mahmood726-cyber/ipd-meta-analysis-pro at 5c783ae2453c0af8201abc143ad9a7bd0255edd9
  (`app/legacy/`).
* The page's `dev/build.py build` does not reproduce the shipped page (4,255,747 vs 3,907,493 bytes,
  first difference at byte 81), so any fix is a patch to the shipped page itself (`app/fix.patch`),
  not a module rebuild.

## 2. Corpus (simulated IPD; `R/build_corpus.R`, base seed 20261103, one seed per dataset)

* **Two-stage:** 27 datasets. Binary (any event), continuous and time-to-event outcomes, each at
  k = 2, 3, 5, 10 studies, without and with between-study heterogeneity (24), plus three edge
  datasets: a binary set whose first study has zero events in the treatment arm, a time-to-event set
  with event times rounded up to whole months (tied times), and a continuous set with 3:1 allocation.
  Each dataset is analysed under the page's seven between-study variance options (FE, DL, REML, PM,
  ML, SJ, HE) with the Hartung-Knapp-Sidik-Jonkman option off, and with it on for the six
  random-effects options: 351 configurations.
* **One-stage continuous:** 8 datasets, K = 5, 10 studies, slope variance 0 or 0.5, with and without
  one patient-level covariate.
* **One-stage binary:** 8 datasets, K = 5, 10, random-intercept SD 0.3 or 0.8, with and without one
  covariate; common treatment log-odds ratio -0.5.
* 42,377 patient rows in total. No real patient data are used.

## 3. Page entry points (run in Node, loading the page's own scripts in page order: `harness/`)

* Two-stage: `runAnalysis()` (the Run Analysis button handler) with the form fields set as a user
  sets them (study, treatment, time, event/outcome, outcome type, two-stage approach, method, 95%,
  HKSJ). Numbers are read from `APP.results`. Fields not set keep the defaults written in the page.
* One-stage continuous: `runOneStageIPD()` (the page's public one-stage runner).
* One-stage binary: `OneStageGLMM.fitBinary()`.

## 4. Quantities, R reference and tolerances

All checks: |page - R| <= tol x max(1, |R|). A missing or non-finite page value fails.

| tier | tol | applies to | justification |
|---|---|---|---|
| T1 | 1e-9 | per-study estimates and variances (all outcomes); Q and its p-value; every quantity under FE, DL, HE, SJ | closed form, or Newton-Raphson Cox fit (page stops at step < 1e-8; quadratic convergence leaves error far below 1e-9) |
| T2 | 1e-5 | quantities that depend on an iteratively estimated tau^2 under REML, ML and PM (tau^2, I^2, H^2, estimate, SE, CI, p, PI) | the page reimplements metafor's Fisher scoring and stops when the tau^2 step is below 1e-5 (metafor's own default); the R reference is run with threshold 1e-12 |
| T3 | 1e-4 | one-stage fits (both) | EM-type algorithms with linear convergence, stopped at a maximum parameter change of 1e-7 (continuous) or 1e-6 (binary); the R references are converged far tighter (below) |

**3.1 Two-stage (metafor 5.2-1, survival 3.8-6).** Per-study: binary `escalc("OR")` with its default
correction (0.5 added to the four cells only of a study with a zero cell); continuous `escalc("MD")`
from arm means and SDs (n-1); time-to-event `coxph(Surv(time, event) ~ treatment, ties = "efron")`
with `eps = 1e-12`. Pooling: `rma(yi, vi, method = m)` (FE as `"EE"`), control threshold 1e-12,
tol 1e-14, maxiter 10000. Quantities: estimate, SE, 95% CI, p, tau^2, I^2, H^2, Q, Q p-value; for
random-effects methods a 95% prediction interval mu +/- t_{0.975, k-1} sqrt(tau^2 + SE^2) (Cochrane
Handbook v6.5 convention; SE is the reported SE of mu, HKSJ-adjusted when HKSJ is on). With HKSJ on,
`test = "adhoc"` (the HKSJ variance factor floored at 1, as the page does); checked: estimate, SE,
CI, p, PI. Not checked: a PI under FE (no between-study variance model) and HKSJ for FE (no R
reference); the corpus omits FE+HKSJ.

**3.2 One-stage continuous (lme4 2.0-6).** The page's runner fits y ~ 1 + treatment (+ covariate)
with correlated random intercept and treatment slope by study, maximising the likelihood (its
updates divide by n and K, i.e. maximum likelihood, not REML). Reference: `lmer(..., REML = FALSE)`,
bobyqa with rhoend 1e-12 and maxfun 1e6, singular fits allowed. Oracle self-check: a second
optimiser (Nelder-Mead, FtolAbs 1e-15) must reach a deviance within 1e-8 and fixed effects within
1e-6 of the first; a dataset whose reference fails this is reported by name as "no stable
reference" and its checks are reported separately, outside N/N (they are not counted as passes).
Quantities: treatment estimate, SE, Wald 95% CI, p, slope variance, intercept variance,
intercept-slope covariance, residual variance, and PI = est +/- t_{0.975, K-1} sqrt(SE^2 + slope variance).

**3.3 One-stage binary.** The page's fitter is penalised quasi-likelihood (its own label: "PQL,
Breslow & Clayton 1993"): random study intercept, common treatment (and covariate) effect,
binomial dispersion fixed at 1, the intercept variance updated by an EM step (a maximum-likelihood
update of the working linear mixed model). Reference `R/pql.R`, written independently: at each PQL
step the working-model likelihood is maximised directly over tau^2 (beta profiled by GLS), iterated
to a maximum change below 1e-12; SE from (X'V^-1 X)^-1 at the fixed point. Oracle self-check: the
working-model score for tau^2 is below 1e-6 in absolute value at the solution (or tau^2 is at the
lower bound). Quantities: treatment log-OR, SE, Wald 95% CI, p, intercept variance.
Descriptive, not gated: `glmer` (Laplace, nAGQ = 1, and nAGQ = 20) estimates for the same model,
reported as differences from the page.

## 5. Specification checks (pass/fail, reported separately from the numeric N/N)

* **S1** (each one-stage binary dataset): the page does not report a prediction interval or an I^2
  for the treatment effect computed from the random-intercept variance (the model assumes a common
  treatment effect, so the intercept variance says nothing about treatment-effect heterogeneity).
* **S4** (once): choosing "One-Stage (Mixed-effects model)" in the analysis form does not silently
  return the two-stage REML result.
* **S5** (each one-stage continuous dataset): the page does not report a Cochran-type Q and p-value
  that are a transformation of its model-based I^2 (Q = (K - 1)/(1 - I^2)), which is not a test.
* S3 (recorded, not a pass/fail check): which one-stage functions are reachable at page scope.

## 6. Planted defects (applied to the corrected-page capture; each must ADD at least one failure)

* **P1** a two-stage DL pooled estimate moved by 1e-8 x max(1, |R|) (10 x T1).
* **P2** one two-stage configuration dropped.
* **P3** a REML tau^2 (first configuration with tau^2 > 0) moved by 1e-4 x max(1, |R|) (10 x T2).
* **P4** a one-stage continuous treatment estimate moved by 1e-3 x max(1, |R|) (10 x T3).
* **P5** a one-stage binary intercept variance moved by 1e-3 x max(1, |R|) (10 x T3).

## 7. Reporting

Counts are reported as passed/total for: the original page, the corrected page (if any fix is made),
and the legacy page; numeric checks and specification checks separately; never rounded to "pass".
Any fix is made on a local branch `f1000/p60-ipdma` of the allmeta clone, with a failing test first,
and is never pushed.

## 8. Facts observed before this pre-registration (disclosed)

From reading the page source and loading it (no comparison with R had been made):
* `Stats.tQuantile(0.975, 4)` evaluated in the loaded page returned 3.4954 (R `qt(0.975, 4)` = 2.7764).
* The two-stage binary per-study log-OR adds 0.5 to every cell of every study.
* The two-stage prediction interval uses t with k - 2 degrees of freedom.
* `Stats.normalCDF` is the Abramowitz-Stegun 26.2.17 polynomial (absolute error up to 7.5e-8).
* The per-study Cox fit processes tied times one subject at a time (neither Breslow nor Efron).
* `runAnalysis()` reads the "analysis approach" field but always runs the two-stage pipeline.
* A function in the page (`runPatientClustering`) is never closed, so about 27,000 later lines,
  including `runOneStageIPDMA`, are nested inside it and are not reachable at page scope.
* The one-stage binary fitter reports an I^2 and prediction interval for the treatment effect from
  the random-intercept variance.
* A harness smoke test ran the three entry points on a 3-4 study toy dataset that is not in the
  corpus, to confirm the harness returns numbers; its output was not compared with R.

## 9. Out of scope (stated limits)

One-stage time-to-event (shared-frailty Cox), Bayesian, network, imputation, dose-response and the
other add-on modules; the page's plots, exports and report text other than S4/S5; real IPD (no
dataset with a confirmed CC BY or equivalent open licence was found without a download).

## Amendments

All three amendments below were made after the first R reference run reported 72/81 oracle
self-checks and **before any page output was compared with R** (they change only the R side).

* **A1 (before comparison).** The check "metafor at its default threshold lands within T2 of the
  tight reference" was listed among the oracle self-checks, but it tests the premise of T2, not the
  oracle. It failed: the largest relative tau^2 gap was 2.62e-5 (> T2 = 1e-5). It is moved to a
  descriptive record (`refs/oracle.json` -> `descriptive`). **T2 is not changed.** Consequence stated in
  advance: because the page copies metafor's default stopping rule (step < 1e-5), some REML/ML
  configurations may miss T2 by a margin of this size; any such failure is reported as a failure.
* **A2 (before comparison).** The lme4 cross-check used Nelder-Mead alone, which stopped short of the
  bobyqa optimum by up to 1.04e-7 in deviance and 1.1e-6 in a fixed effect on 3/8 datasets. The
  cross-check is now: bobyqa restarted from the Nelder-Mead solution must reproduce the first bobyqa
  fit (deviance within 1e-8, fixed effects within 1e-7). The reference values themselves (first
  bobyqa fit) are unchanged.
* **A3 (before comparison).** The reference PQL maximised the working likelihood with `optimize`
  (golden section), whose precision on a flat optimum is about 1e-8 relative; the fixed-point
  iteration then failed to settle (5/8 datasets reached 2,000 iterations; tau^2 score up to 1.1e-5).
  tau^2 is now the root of the analytic profile score (`uniroot`, tol 1e-15; zero when the score at 0
  is not positive); loop tolerance 1e-11; self-check |score| < 1e-8. The estimator is unchanged.

Amendments made after page results were seen (all **post hoc**; none changes a tolerance, a quantity,
the corpus or the R reference):

* **A4 (post hoc, provenance).** The first captures used the page as checked out on Windows, where the
  repository's `text` attribute converts line endings to CRLF. The archived snapshots are now the git
  blob bytes (`git show <commit>:<path>`, LF, as served) followed by `tools/redact_emails.py`;
  `app/SOURCE_SHA256` records both hashes. The original-page capture from the blob bytes is identical
  to the CRLF capture apart from the recorded script-block byte counts (all numbers identical), so the
  pre-registered original count is unchanged (1790/3754).
* **A5 (post hoc, descriptive only).** `R/attribution.R` assigns each original-page failure to the
  first matching root cause (`results/failure_attribution.csv`). It does not change any count.
* Fix history (not an amendment; reported for completeness): the first fix commit c90874e scored
  3711/3754 numeric and 17/17 specification checks (`results/history/`); its 43 failures were the
  one-stage continuous fits on the 5 datasets whose maximum-likelihood estimate is singular. The second
  fix commit 39e56f2 (ML by profiled-deviance minimisation) scores 3754/3754 and 17/17.

