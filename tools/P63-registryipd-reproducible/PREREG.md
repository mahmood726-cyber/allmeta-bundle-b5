# PREREG - registry-ipd validation (paper 63)

Written 3 Nov 2026, committed before any app-vs-R result, any re-run of the repository's validation scripts and any
trace of a PAPER.md number. Amendments are appended below as A1, A2, ... with date, reason and whether they were made
before or after a result (post hoc). Pre-registered and amended counts are both reported.

## Object under test

* Source: GitHub `mahmood726-cyber/registry-ipd`, branch `master`, commit `19d0426066c60f0d709efa73884c1068426a4b19`
  (HEAD on 3 Nov 2026). `PAPER.md` at that commit is the manuscript being traced.
* The engine is `src/engine.js` (UMD; `window.RIPD` in the browser). Two web pages ship it:
  * `index.html` - loads `src/engine.js` and `examples/examples.js` with `<script src>` (the GitHub Pages page);
  * `dist/registry-ipd.html` - the offline web page made by `build.js`, with both scripts inlined.
  Both pages are run as the page runs them: the harness reads the page HTML, takes its scripts in document order
  (external `src` files read from the snapshot, inline blocks as written) and evaluates the engine script in a Node `vm`
  context whose global object is `self`/`window`, then calls `window.RIPD`. No engine code is re-implemented in the
  harness.
* Observed while preparing this document (a property of the snapshot, not a validation result): the engine inlined in
  `dist/registry-ipd.html` is NOT identical to `src/engine.js` (98 diff lines; the HEAD commit's engine fixes were not
  rebuilt into the offline page). Both pages are therefore scored separately ("index" and "dist" variants).
* Observed while preparing this document: the repository has no LICENSE file although `PAPER.md` and `package.json`
  say MIT; and `realipd/goldstandard_results.json` holds two datasets (`diabetic`, `retinopathy`) with identical
  result rows. Both are recorded for the trace (Gate 3), not acted on here.

## Data and licences

* ClinicalTrials.gov-derived content only as already committed in the repository: `dist/pseudo_ipd/registry_pseudo_ipd.csv`
  (886 two-arm comparisons of reconstructed pseudo-IPD, 259,369 rows, made by the engine from AACT results tables) and
  `realipd/pseudo_ipd_manifest.json`; the two real trials bundled in `examples/examples.js` (NCT01524783, NCT00725985).
  ClinicalTrials.gov content is a work of the US federal government (public domain in the US). No ClinicalTrials.gov API
  call and no AACT download is made in this lane.
* Synthetic: `benchmark/aact/BENCH-01..20.json` (registry-style synthetic trials with at-risk tables) and the three
  synthetic examples in `examples/examples.js`.
* True patient-level data for the repository's own validation scripts, rebuilt in R from CRAN packages installed in the
  lane library (`survival`, `KMsurv`, `asaur`, `boot`) or taken from the repository's committed `realipd/more/*.csv`.
  The 20 cBioPortal cohorts (`cbio_*`, `cbio2_*`) need the cBioPortal API and are NOT rebuilt; every number that
  depends on them is classed as not re-computable (Gate 3).
* Reconstructed data are pseudo-IPD. Nothing in this archive measures or claims IPD-level accuracy of the
  reconstruction; Gate 1 is agreement between the page's estimators and R on the same rows, Gate 2 is agreement between
  two implementations of Guyot et al. (2012), Gate 3 is a trace of the manuscript's numbers.

## Oracles and tolerances

TOL = 1e-9 relative to max(1, |R|) unless stated.

* `survival` (CRAN; version recorded and checked): `survfit` Kaplan-Meier (time, surv), median (`summary(fit)$table`),
  restricted mean (`summary(fit, rmean = tau)$table[, "rmean"]`), Aalen-Johansen (`survfit(Surv(time, factor(cause)) ~ 1)`,
  `pstate`), `coxph(..., ties = "breslow")`.
* `quadprog::solve.QP` for the Titman-style censoring QP stated in PAPER.md section 3.
* `IPDfromKM::preprocess` + `IPDfromKM::getIPD` (Guyot et al. 2012 as implemented in IPDfromKM).
* R specification re-implementations (no package exists): linear-interpolated median as documented in
  `medianFromKM(..., {interpolate: true})`; the QP realisation step of `reconstructArmQP` as documented in its comment
  and in PAPER.md; the ridge-penalised Breslow Newton fit used when the engine reports `penalized = true`.
* Cox log-HR: tolerance 1e-7 absolute. Justification: both sides are iterative; the engine stops when the Newton step
  is below 1e-8 (quadratic convergence makes the remaining error far smaller), `coxph` stops at relative log-likelihood
  change 1e-9. 1e-7 is ten times looser than the engine's own stopping step.
* QP closed form vs `solve.QP`: 1e-8 relative to max(1, |c|) (dual active-set solver, double precision).

## Gate 1 - the pages' estimators and reconstruction steps vs R (primary; pass only at N/N)

Corpus C1: the 886 comparisons of `registry_pseudo_ipd.csv` (arm `exp` = experimental, x = 1). Checks:

* G1a KM curve, per arm: the distinct times and S(t) from `_.kmFromIPD` vs `survfit` (all times, all S within TOL).
* G1b step median, per arm: `_.medianFromKM(km)` vs the `survfit` median (NA <-> null).
* G1c interpolated median, per arm: `_.medianFromKM(km, {interpolate: true})` vs the R specification.
* G1d RMST, per arm: `_.rmst(km, tau)` with tau = the smaller of the two arms' largest time vs `survfit` rmean.
* G1e Cox log-HR, per comparison: `_.coxLogHR` beta vs `coxph(ties = "breslow")` (or the ridge specification when the
  engine reports penalized).

Corpus C2 (inputs of the reconstruction): arms of BENCH-01..20, the 5 trials of `examples/examples.js` with Tier-A
curves, and the registry-style coarse summaries (8 timepoints + N + total events per arm, built by R from survfit
exactly as `validate/goldstandard.js` documents) of every non-cBioPortal gold-standard dataset that can be rebuilt.

* G1f QP realisation, per arm with a posted total-event count: the pseudo-IPD of `_.reconstructArmQP` vs the R
  specification (same row count, events and censorings at the same times within TOL).
* G1g Aalen-Johansen, per configuration: `_.cifAalenJohansen` CIF1 and CIF2 at every time vs `survfit` pstate, on
  `aidssi` (all, and each `ccr5` arm) and on 10 seeded synthetic competing-risk sets with ties.

Oracle self-checks (app-independent; must be N/N): for every C2 arm with a posted total-event count below the curve-only
ceiling E0, the closed-form minimum-norm censoring vector c_k = max(0, lambda A_k) equals `solve.QP` within tolerance.

## Gate 2 - Guyot reconstruction vs IPDfromKM (pre-registered exact agreement; reported as counts)

For every C2 arm, `_.reconstructArmGuyot` (which the code calls a "faithful port of Guyot et al. KM.reconstruct" and
PAPER.md "a faithful port of Guyot's iterative inverse-KM") vs `IPDfromKM::getIPD` given the same (t, S) points, the
same at-risk table (or N at time 0 when none is posted) and the same total events: X1 total events equal; X2 total
censored equal; X3 KM median of the two pseudo-IPD sets equal within TOL. Descriptive: Cox HR of the two-arm
reconstructions from each implementation and their ratio. Gate 2 is not required to be N/N; its counts are reported.

## Gate 3 - PAPER.md trace

Every number in PAPER.md that is a result (not a citation, date, version or equation index) is listed in
`trace/claims.csv` with its line, the displayed value and the source the repository gives or implies. Each is classed:

* R - re-computed: re-running the repository's own script (unchanged, from the pinned snapshot) on data rebuilt in this
  lane gives the displayed value at the displayed precision ("~x" and "x%" compared after rounding to the displayed
  digits; a range "a-b" must reproduce both ends).
* C - matches a committed result: the displayed value equals (same rounding rule) a value in a committed result file or
  is derived from committed rows with the repository's own aggregation, but the inputs are not in the repository
  (AACT snapshot, PubMed cache, cBioPortal) so it cannot be re-computed here.
* W - wrong: the displayed value disagrees with its source, or with another statement of the same quantity in PAPER.md.
* U - unsupported: no committed result or script produces it.

Re-runs: `validate/goldstandard.js` and the scripts that reuse its configurations (`titman_qp.js`,
`goldstandard_uncertainty.js`, `uncertainty_calibration.js`, `goldstandard_cr.js`, `sensitivity_anchors.js`,
`headtohead.js`, `tierb_validation.js`, `advanced_estimators.js`) restricted to the non-cBioPortal datasets; each
re-computed per-dataset row is compared field by field with the committed result file (exact equality of the
committed rounded values), counted as rows reproduced N/N per script. Aggregates that include cBioPortal rows are class
C at best. The repository's own `npm test` and `node validate/verify_headlines.js` are run and their counts recorded.

## Planted defects (each must make Gate 1 fail on the scored capture)

* P1 one KM survival value multiplied by (1 + 1e-8) (above TOL = 1e-9).
* P2 one comparison dropped from the capture.
* P3 one Cox log-HR increased by 1e-6 absolute (ten times the Cox tolerance).
* P4 one QP pseudo-IPD event time increased by 1e-6 (above TOL).

## Fixes

A defect found by the gates is fixed in the source repository on local branch `f1000/p63-registryipd` with a failing
test committed first; the fixed pages are re-captured and scored ("fixed" counts) next to the original counts. Nothing
is pushed. Changes to this protocol after a result are amendments labelled post hoc.

## Fresh-copy run

`validate.R` is re-run from a `git archive` copy of this archive made outside the lane; the copy's commit sha is written
into the copy (`COMMIT`) and printed in the log.

## Amendments

### A1 (3 Nov 2026; before any gate count, after the R reference failed to build)
Two of the 886 committed comparisons have an empty arm (NCT01875237 comparison 292: 1 experimental row, 0 control;
NCT03126227 comparison 556: 0 experimental, 20 control; the committed manifest reports HR 1 for both). `survfit`
refuses an empty data set. The R reference for an empty arm is defined as: no KM steps, no median, RMST 0, largest
time 0 (so tau = 0 for that comparison); the Cox reference is the ridge specification (one arm has no events). Both
comparisons stay in the corpus. The empty-arm comparisons themselves are recorded as a finding about the committed
export (Gate 3).

### A2 (3 Nov 2026; post hoc, after the first scoring run)
Pre-registered planted defect P1 multiplied the second KM value of the first comparison's experimental arm by
(1 + 1e-8). That value is S = 0.0909, so the change was 9.1e-10, below TOL = 1e-9 (absolute for S < 1), and P1 was
NOT rejected: the pre-registered planted set rejected 3 of 4. P1a (amended) multiplies the first KM value in
[0.5, 1) (comparisons in corpus order, experimental arm first) by (1 + 1e-8), a change of at least 5e-9. Both P1 and P1a are run and reported; the gate
requires the amended set (P1a, P2, P3, P4).

### A3 (3 Nov 2026; post hoc, after the first scoring run)
Gate 1 G1b (step median) failed on 89 of 1,772 arms of the original pages: every failure is an exact S = 0.5 plateau,
where `survfit` returns the midpoint to the next drop and the engine returned the plateau start. The engine was
corrected on branch `f1000/p63-registryipd` (failing test first). The repository's own test `test/engine.spec.js`
"kmFromIPD + median + rmst on a hand example" pinned the plateau start (2) on four rows where `survfit` gives 3; its
assertion was changed to 3 in the fix commit, with the R value recorded in the test comment. The offline page
`dist/registry-ipd.html` was rebuilt with the repository's own `build.js`. Original-page counts are reported unchanged.

### A4 (3 Nov 2026; post hoc, after the first trace run)
Two trace-script errors were corrected after the first run (rules unchanged): the half-up rounding helper failed for
rounding to hundreds (C03 "~600" was compared as NaN and scored W), and the competing-risk claims C17/C18 selected the
aidssi row by the pattern "aidssi" while the committed row is labelled "AIDS (event) vs SI (competing)" (both scored on
an empty selection). First-run trace counts: R 1, C 47, W 17, U 4 (69 claims); corrected counts are reported beside them.
