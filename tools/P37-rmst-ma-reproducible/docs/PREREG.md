# PREREG — paper 37 (RMST meta-analysis) validation plan

Written 2026-10-24 ~15:55 BST, BEFORE any corpus result was computed (no R process had been started in this lane; no app output on
the corpus had been captured). Only engine-property observation made beforehand: ma-core `_qnorm(0.975)` relative error 8.1e-10
(STATUS.md 15:50). Any later change to this plan is appended under "Amendments" with a time stamp and reason; nothing above that line
is edited after results exist.

## 1. Software under test (two scopes)
- **Scope A — allmeta `rmst-ma/`** (`rmst-ma/index.html` + `shared/ma-core.js`) at allmeta main
  31e48df21ba12b1d69618417387714e5d897811b. Input `label, RMST difference, SE`; REML (default), PM, DL, FE; Wald (z) 95% CI;
  95% PI mu +/- t(0.975, k-1) sqrt(tau2 + SE^2) for random effects; I2 (tau2-based for RE, Q-based for FE).
- **Scope B — rmst-meta dashboard** (`rmst-meta.html`, repo mahmood726-cyber/rmst-meta, master HEAD at clone time). Two-arm input
  (RMST and SE per arm, tau per row) or difference input; DL and REML; "HKSJ" with variance floored at the RE variance; PI; Q, p(Q);
  Egger test; leave-one-out (REML); tau-horizon sensitivity table.
- The page script is run unmodified in Node (shared scripts loaded in page order) against a simulated document; captured objects:
  `window._almLastRMST()` (A) and the global `lastResults` (B), plus the rendered strings listed in section 5.

## 2. Reference (oracle)
- R 4.6.0 (`R_ENVIRON_USER=NUL`), metafor 5.2-1, survRM2 1.0-4, survival (version as installed, recorded), metadat 1.6-0,
  jsonlite (recorded). Versions are ASSERTED fail-closed in every R script.
- Pooling: `rma(yi, sei = se, method = m, test = "z")`, m in REML/PM/DL/FE, control `list(threshold = 1e-12, maxiter = 10000,
  stepadj = 0.5, tol = .Machine$double.eps^0.75)`. PI formed explicitly: mu +/- qt(0.975, k - 1) * sqrt(tau2 + se^2) (Cochrane
  Handbook v6.5 convention, the stated convention of both pages' documentation/allmeta). metafor's own `predict()` (z-based) is
  recorded for information only.
- HKSJ (scope B): the page floors the HKSJ variance at the RE variance, i.e. metafor `test = "adhoc"`; reference = `rma(..., test =
  "adhoc")` CI with t(k-1). Also recorded: `test = "knha"` (unfloored) for information.
- Q, p(Q) = `pchisq(Q, k-1, lower.tail = FALSE)`; I2 = metafor's I2 for the method (tau2-based for RE; FE: max(0,100(Q-df)/Q)).
- Egger (scope B): `regtest(rma(yi, sei, method = "FE"), model = "lm", predictor = "sei")`; app intercept <-> coefficient of sei,
  t, p (t, k-2 df).
- Leave-one-out (scope B): `leave1out()` on the REML fit (estimate, ci.lb, ci.ub, I2).
- Per-trial RMST: `survRM2::rmst2(time, status, arm, tau)`; arm RMST and SE from `RMST.arm1/RMST.arm0$rmst`; difference = arm1 - arm0,
  SE = sqrt(se1^2 + se0^2) (survRM2 unadjusted difference row checked for consistency).

## 3. Pre-registered corpus
Per-"trial" RMST differences computed with survRM2 from two-arm survival data distributed with R (package `survival`), each stratum of
a pre-specified stratifier treated as one trial. Rule: a stratum enters if each arm has >= 5 subjects and >= 1 event before tau and
both arm SEs are > 0; exclusions are ledgered. Horizon rule per dataset: tau_max = min over entered strata of survRM2's admissible
maximum (minimum over arms of the largest observed time); horizons tau1 = floor(tau_max) and tau2 = round(tau_max / 2) in the
dataset's native unit (stated per dataset). If an entered stratum fails at a horizon, it is dropped at that horizon only (ledgered).

| id | data | arm (1 vs 0) | event | stratifier ("trials") | unit |
|---|---|---|---|---|---|
| veteran | survival::veteran | trt 2 vs 1 | status | celltype | days |
| pbc | survival::pbc (trt not NA) | trt 1 vs 2 | status == 2 | stage | days |
| colon | survival::colon, etype 2, rx Lev+5FU vs Obs | rx | status | extent | days |
| gbsg | survival::gbsg | hormon 1 vs 0 | status | grade | days |
| rotterdam | survival::rotterdam | chemo 1 vs 0 | death | size | days |
| lung | survival::lung | sex 2 vs 1 | status == 2 | ph.ecog | days |
| cgd | survival::cgd, enum == 1 | treat rIFN-g vs placebo | status | center | days |
| ovarian | survival::ovarian | rx 2 vs 1 | fustat | resid.ds | days |
| retinopathy | survival::retinopathy | trt 1 vs 0 | status | type | months |
| myeloid | survival::myeloid | trt B vs A | death | sex | days |

metadat 1.6-0: all datasets screened for per-trial RMST differences (names/descriptions containing "rmst"/"restricted mean");
any found are added; expected none (screen ledgered either way). survRM2 example: `rmst2.sample.data()` at tau = 10 (single trial;
arm-level path and k = 1 refusal).

Configurations: scope A = every (dataset, horizon) x {REML, PM, DL, FE}; scope B = every (dataset, horizon) x {difference input,
two-arm input}, each capture holding DL, REML, HKSJ, PI, Q, p(Q), Egger (k >= 3), LOO.

Probes (each a pre-registered expected behaviour):
- P1 tau* beyond follow-up: for each dataset, rmst2 at tau = 1.1 x tau_max for the limiting stratum -> survRM2 must refuse (error);
  the corpus builder must refuse to emit that horizon (fail-closed). Counted as refusal checks.
- P2 k = 2 (ovarian, retinopathy, myeloid): pooled normally; PI with t(0.975, 1).
- P3 k = 1 (survRM2 example; one valid row): both pages refuse to pool ("at least 2").
- P4 malformed numbers (`1.2abc`, `0.4e`, `--1`): row must be excluded (A: textarea; B: CSV import).
- P5 SE <= 0, missing field: row excluded.
- P6 tau2 boundary (identical differences) and large-unit inputs (differences in days, |y| > 100).
- P7 mixed horizons (scope B; rows with different tau): the page must not report a single pooled estimate across different tau*
  (refusal or explicit per-horizon results only); scope A has no tau field -> not applicable, recorded.

## 4. Tolerances
Normalised difference |app - R| / max(1, |R|):
- <= 1e-9 for all closed-form quantities (FE, DL, HKSJ given tau2, two-arm difference and SE, Q, p(Q), Egger, CIs, PIs, weights) and
  for every quantity downstream of an iterative tau2 (mu, SE, CI, PI, I2, LOO);
- <= 1e-6 for the iterative PM and REML tau2 alone (R and the apps stop iterative searches by different rules; tau2 is flat at the
  optimum, so a 1e-6 relative tau2 error moves downstream values by far less than 1e-9 in the corpus scale — checked, not assumed,
  by the downstream 1e-9 rule);
- I2 compared on the 0-1 scale with 1e-9;
- k, membership (which rows pooled), refusal state, strings: exact. Displayed strings: equal to the page's own formatting
  (`Number.prototype.toFixed` at the page's decimals) applied to the R value; a mismatch caused only by a rounding boundary with
  |app - R| within tolerance is counted as pass and listed.

## 5. Gate and planted defects
Node gate prints `N/N checks pass` per scope and fails (non-zero exit) on any failure or missing configuration.
Planted defects that MUST make the gate fail (recorded with output): (D1) perturb one captured app value by +1e-8 relative;
(D2) drop one configuration from the capture; (D3) one exact string changed.
Any app defect found: failing test first, root cause, fix committed on allmeta branch `f1000/p37-rmst-ma` (scope A). Scope B lives in
another repository where this lane may not commit: its fixes are delivered as a patch in the archive and listed for the coordinator.
Report original-page vs fixed counts for both scopes.

## 6. Worked example
Pre-registered selection: a CC-BY oncology meta-analysis reporting per-trial RMST differences (or reconstructable KM curves) at a
common tau*, chosen before any app run on it. Status at writing: literature tools (PubMed MCP) and web fetch are NOT available in
this session, so no publication can be selected or verified. Interim (clearly labelled as such in every output): real oncology
trial IPD shipped with R — survival::colon (adjuvant levamisole + fluorouracil vs observation, death) stratified by tumour extent, at
the corpus horizon — used only to exercise the pages and capture figures; to be replaced when a CC-BY meta-analysis can be sourced.

## Amendments
(none yet)

### A1 - 2026-10-31 (Claude, node baseimage; BEFORE any corpus or worked-example result)
Lane relaunched on node baseimage (copy of the desktop lane; desktop untouched). Literature access now available (PubMed connector,
web fetch). Worked example selected per section 6: Oncologist 2026, DOI 10.1093/oncolo/oyag175 (PMID 42104118, PMC13264436),
CC BY 4.0 verified on the PMC article page; six placebo-controlled phase III mCRC trials, per-trial 12-month RMST differences with
95% CI for OS (Fig 4D) and PFS (Fig 5D); tau* = 12 months. Extracted values: work/worked_example/worked_example_extracted.csv;
provenance: work/worked_example/SOURCE.md. SE derived as (hi - lo)/(2 qnorm(0.975)). The worked example is added to the gate as
extra configurations (ids WE-OS, WE-PFS; scope A x {REML, PM, DL, FE}; scope B difference input at tau = 12) checked under the
section-4 rules; it is reported separately from the pre-registered corpus counts. The interim survival::colon example is retained
(it is already part of the corpus as colon@tau1/tau2) but is no longer the worked example.

### A2 - 2026-10-31 (Claude; BEFORE any corpus result)
jsonlite pinned at 2.0.0 in work/R/versions.R (JSONLITE_PIN placeholder filled): `Rscript --no-environ work/R/install.R` (exit 0)
installed survRM2 1.0.4 into the lane Rlib; jsonlite 2.0.0 was already in the R 4.6.0 site library and is used from there.
Versions found: R 4.6.0, metafor 5.2.1, survRM2 1.0.4, survival 3.8.6, metadat 1.6.0, jsonlite 2.0.0 (all as pre-registered).

### A3 - 2026-10-31 (Claude; BEFORE any reference result existed)
work/R/reference.R stopped on its own guard: in metafor 5.2-1, `regtest(..., model = "lm", ret.fit = TRUE)$fit` names its
coefficients `Xintrcpt`, `Xsei` (lm on metafor's model matrix), not `(Intercept)`, `sei` as the script assumed. Harness fix only:
the guard now requires `Xintrcpt`, `Xsei` and additionally asserts that regtest's t equals the Xsei coefficient / SE (1e-12);
the mapping (Egger intercept = sei coefficient; slope = coefficient at sei = 0) is unchanged. No method or tolerance change.
Also recorded: the metadat screen (section 3) found 2 Rd files matching "restricted mean|RMST" (listed in corpus.json
metadat_screen.hits); see A4 for their classification.

### A4 - 2026-10-31 (Claude; BEFORE any reference result existed)
(a) metadat screen: the 2 hits are false positives of the case-insensitive pattern "RMST" inside author surnames
(dat.bartos2023: "Armstrong"; dat.stowe2010: "Furmston"); neither holds RMST data (coin flips; Parkinson's disease adjuvant
therapy). No metadat dataset is added; the screen count is reported as 116 Rd files screened, 0 RMST datasets.
(b) The oracle stopped on metafor's error "Value of 'tau2.max' too low" for a fit set in days (RMST differences of hundreds of
days; between-stratum tau2 above metafor's default search bound of 100). The reference control list gains tau2.max = 1e10 (a
search bound only; estimator, convergence threshold and all tolerances unchanged). Recorded in results/reference.json "control".

### A5 - 2026-10-31 (Claude; BEFORE any reference result existed)
Root cause (diagnosed by refitting every fit set x method x test, ops/diag.R): only ovarian@tau1 (k = 2, RMST differences in days,
REML tau2 = 65894.4) fails, with "Fisher scoring algorithm did not converge". metafor's REML threshold is an absolute change in
tau2; 1e-12 is below the floating-point spacing at tau2 ~ 6.6e4 (~1.5e-11), so convergence is impossible, not slow. Fix
(oracle convergence rule only, no estimator change): REML runs to a relative threshold 1e-12 x max(1, tau2), implemented as a
pilot fit (threshold 1e-8) giving t0, then, if t0 > 1, the fit with threshold 1e-12 x t0 started at t0; for t0 <= 1 the control
is unchanged. The number of fits so treated is written to reference.json (reml_relative_threshold_fits). Tolerances unchanged.

### A6 - 2026-10-31 (Claude; AFTER the first gate result on the original pages - disclosed as post-result)
The first gate run showed reference value NA for leave-one-out rows of rotterdam@tau1 and rotterdam@tau2 (rows 1 and 3): the
full-data REML tau2 is ~1e-13, so A5's relative threshold did not apply, but metafor's leave1out() reuses that control for the
k = 2 subsets whose tau2 is large, and Fisher scoring could not converge (same root cause as A5). An NA reference is not an
oracle value, so the oracle now refits each omitted-study subset with the same fitone() rule (A5). Where leave1out() is finite
both must agree; the maximum normalised difference and the number of NA leave1out rows are written to reference.json
(loo_vs_leave1out_maxdiff, leave1out_na). No estimator, tolerance or gate change; the original-page counts are re-run on the
corrected reference and the earlier count (scope A 4142/4484, scope B 2135/2912) is superseded and listed here for disclosure.
