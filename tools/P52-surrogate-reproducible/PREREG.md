# PREREG: trial-level surrogate validation web page (allmeta `surrogate-validation/`)

Registered 3 Nov 2026, before any app output was compared with any reference value.

## 1. Object under test

allmeta commit `72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1` (GitHub org mahmood726-cyber), web page
`surrogate-validation/index.html`, whose engine is `shared/surrogate-v1.js` (`AlmSurrogate.analyze`). The page is driven
through its own text area (`#f-data`) and its own Validate button (`#btn-run`) in Node.js: the harness loads the page's
scripts in a vm context with a minimal simulated document (UI-only scripts `../shared/toast.js` and
`../hub/shared/a11y-landmarks.js` are not loaded; they contain no statistics). Values are read from
`window.__lastSurrogate` (the object the page renders) and from the rendered result HTML.

What the page computes (read from the source before registration):

| id | app quantity | definition in the source |
|---|---|---|
| Q1 | `slope`, `intercept` | weighted least squares of final effect f on surrogate effect s, weights w = 1/SE(f)^2 |
| Q2 | `r2_naive` | weighted R^2 = 1 - WRSS / sum w (f - weighted mean f)^2 |
| Q3 | `pearson` | unweighted Pearson correlation of s and f |
| Q4 | `Q`, `df`, `i2` | Cochran Q of the final effects (fixed effect), df = k - 1, I^2 = max(0, (Q - df)/Q) |
| Q5 | `adj_degenerate` | TRUE when Q <= k - 1, or var(f) - mean(SE^2) <= 0.25 var(f), or var(s) <= 0 |
| Q6 | `r2_adj` | min(1, cov(s,f)^2 / (var(s) (var(f) - mean(SE^2)))), unweighted, n - 1 denominators; null when Q5 |
| Q7 | `ste` | -intercept/slope (null when abs(slope) <= 1e-12) |
| Q8 | `loo[]`, `loo_min`, `loo_max` | Q2 recomputed leaving out each trial in turn; min and max over finite values |
| Q9 | `ok`, `k` | refusal when fewer than 3 valid rows (finite s, f, SE and SE > 0) |
| Q10 | display | rendered strings: adjusted R^2 (2 dp or "refused"), naive R^2, Pearson r (2 dp), I^2 (0 dp, %), slope (3 dp), STE (2 dp), leave-one-out range (2 dp), verdict class (bad if Q5, ok if r2_adj >= 0.7, else warn) |

The page does NOT compute: a confidence interval for R^2_trial, a slope CI, a bivariate (surrogate and final) random-effects
model, surrogate-side estimation error, within-trial correlation of estimation errors, individual-level surrogacy, or a
prediction-interval-based surrogate threshold effect.

## 2. Oracles (R 4.6.0; versions asserted fail-closed in `R/validate.R`)

| quantity | reference |
|---|---|
| Q1 slope, intercept | metafor 5.2.1 `rma(yi = f, sei = se, mods = ~ s, method = "FE")` coefficients (self-check: `lm(f ~ s, weights = 1/se^2)`) |
| Q2 r2_naive | Surrogate 3.4.3 `TrialLevelMA(Alpha.Vector = s, Beta.Vector = f, N.Vector = 1/se^2, Weighted = TRUE)$Trial.R2[1, 1]` (self-check: 1 - QE(mods)/QE(intercept only) from metafor) |
| Q3 pearson | `stats::cor(s, f)` |
| Q4 Q, df, I^2 | metafor `rma(yi = f, sei = se, method = "FE")`: `QE`, `k - 1`, `I2/100` (self-check: closed form) |
| Q5, Q6 | **specification check only**: an R re-implementation of the rule printed in the page footer and source comments. No package implements this moment estimator. The page calls it "Daniels-Hughes / van Houwelingen"; Daniels & Hughes (1997) is a Bayesian bivariate model and van Houwelingen et al. (2002) a bivariate random-effects model, neither of which is this formula. This is a SPEC QUESTION for the author, not a pass/fail against a package. |
| Q7 ste | closed form -b0/b1 from the metafor coefficients. **Spec question**: the surrogate threshold effect of Burzykowski & Buyse (2006) is defined by the prediction limit of the regression, not by the point crossing; the page reports the point crossing. Checked as a closed form only. |
| Q8 loo | `TrialLevelMA` on each k-1 subset (for a 2-trial subset the weighted R^2 is 1 by construction) |
| Q9 | specification: rows with fewer than 4 comma-separated fields, non-numeric s/f/SE, or SE <= 0 are dropped; k < 3 refuses |
| Q10 | `sprintf("%.<d>f", oracle value)`; "refused" / em dash when the oracle value is NA; a value within 1e-9 relative of a rounding boundary is listed as a tie and not failed |

Undefined values: where the oracle is NA/NaN (e.g. zero variance of s: lm slope NA; constant f: R^2 0/0), the page must
return null (rendered "refused" or a dash); a number there is a failure. Pre-registered expectation for zero variance of
the surrogate effects: slope, intercept, r2_naive, pearson, ste and every LOO R^2 null; adj_degenerate TRUE; r2_adj null.

## 3. Tolerance

All quantities are closed forms: |app - ref| <= 1e-9 x max(1, |ref|). Booleans, k and strings exact. No looser tolerance is
registered.

## 4. Corpus (`R/build_corpus.R`, seed 52052; numbers passed to the page as `%.17g` text, read back identically by R)

A. Synthetic grid, 96 sets: true R^2_trial in {0.9 (strong), 0.5 (moderate), 0 (none)} x k in {5, 30} x within-trial SEs
{homogeneous 0.10; heterogeneous log-uniform 0.03-0.30} x within-trial correlation of estimation errors rho_w in {0, 0.6}
x 4 replicates. True effects (alpha_i, beta_i) bivariate normal, means (-0.30, -0.15), SDs (0.25, 0.20), correlation
sqrt(R^2). Observed s = alpha + e_s, f = beta + e_f, (e_s, e_f) bivariate normal with SDs (SE_s, SE_f) and correlation
rho_w; SE_s = SE_f pattern. The page receives (label, s, f, SE_f) only; it does not model SE_s or rho_w.

B. Edge and probe sets:
E01 k = 2 (refusal); E02-E04 three k = 3 sets; E05 zero variance of s (all s = -0.2, k = 5); E06 constant f (k = 5);
E07 the page's own degenerate test case (flat f); E08 slope exactly 0 by symmetry (s = -1, -0.5, 0.5, 1; f = 0.3, 0.1,
0.1, 0.3; equal SE); E09 large surrogate offset (s = 50 + N(0, 0.05^2), k = 10, strong); E10 very precise trials (SE
0.005, strong, k = 8); E11 adjusted R^2 above 1 before clipping (near-collinear, k = 6); E12 the page's built-in example;
E13 the repository test's PAIRS; E14 tied surrogate values (k = 6); E15 large k = 200 (strong, heterogeneous SE);
E16 parse probe (comment line, blank line, a row with SE = 0, a row with 3 fields, a row with non-numeric s, then 5 valid
rows; expected k = 5); E17 k = 4 with one SE = -0.1 row (dropped; k = 3).

## 5. Gate

N/N over all checks (each scalar, each LOO entry, each display string, k/ok). Reported for the ORIGINAL page and, if any
defect is fixed on local branch `f1000/p52-surrogate`, for the FIXED page. Oracle self-checks (package vs closed form)
are reported separately and must all pass. Never call a not-N/N result a pass.

Planted defects (each must make the gate fail against the capture that otherwise passes):
P1 slope of one configuration x (1 + 1e-8); P2 one configuration dropped from the capture;
P3 one non-degenerate configuration relabelled degenerate (adj_degenerate TRUE, r2_adj null).

## 6. Descriptive (not gated)

Truth recovery of the page's naive and adjusted R^2 against the true R^2_trial: for each grid cell, 1,000 Monte Carlo
data sets (seed 52053) run through the page's engine; mean naive R^2, mean adjusted R^2 among non-refused sets, and
refusal rate. Reported as a property of the method, not as pass/fail.

## 7. Worked example

Only a trial-level (or derivable) PFS/OS data set under a licence confirmed open on its licence page. Candidates read on
3 Nov 2026: (a) Frontiers in Oncology 2025, doi:10.3389/fonc.2025.1541086 (melanoma): no per-trial HR table in the
text (figures only); (b) Frontiers in Oncology 2022, doi:10.3389/fonc.2022.810580 (limited-stage SCLC): CC BY, but
per-trial HRs without CIs (no SE for the final effect); (c) Lancet Oncol 2014;15:297 (melanoma, Table 2 with HR and 95% CI
per trial): author manuscript in PMC, no open licence; (d) `Ovarian` data in the R package Surrogate 3.4.3 (individual
patient data from four trials, Ovarian Cancer Meta-Analysis Project 1991; package licence GPL-2 | GPL-3 on its CRAN page;
no separate data licence). (d) is the only candidate with an open licence; it is GPL, not CC BY, so its use is an open
decision for Mahmood. It is generated at run time from the installed package and not redistributed.

Pre-specified analysis of (d), reported separately from the main gate: unit = centre (`Center`); stage 1 as in
`Surrogate::TwoStageSurvSurv` (centres with >= 3 patients in each arm; Cox log HR, Breslow ties, for PFS = surrogate and
OS = final); SE(final) = the Cox standard error of the OS log HR from the same fit; centres excluded when either
coefficient or SE is non-finite, abs(log HR) > 5, or coxph warns. The page receives (centre, PFS log HR, OS log HR,
SE). Checks: Q1-Q10 against the oracles above. Descriptive: `TwoStageSurvSurv(..., Weighted = TRUE)` R2.ht (weights =
centre size, the package default) beside the page's naive R^2 (weights 1/SE^2) and adjusted R^2.

## Amendments

Both amendments below were made AFTER the pre-registered run (commit 5930ad2: original page 4,401 of 4,423 checks) and are
**post hoc**. Results are reported under the pre-registered rules and under the amended rules.

**A1 (post hoc, 3 Nov 2026): constant final effects make R^2 undefined in the oracle.** Section 2 states that for
constant f the weighted R^2 is 0/0 and the page must return null. The oracle as coded did not implement this:
`TrialLevelMA` (via `lm`) returned 0.574 for E06 because the model and residual sums of squares are both rounding
residue (about 1e-33). The oracle now returns NA for Q2/Q8 whenever all final effects in the (sub)set are exactly equal,
as section 2 says. Affects E06 only (r2_naive, loo[1..5], loo_min, loo_max and two display strings: 10 checks).

**A2 (post hoc, 3 Nov 2026): the sign of a displayed zero is not compared.** E11 has intercept 0 in exact arithmetic,
so STE = -intercept/slope is rounding residue of either sign (page 0.00, R -0.00; numeric check passed). When both the
page string and the expected string are zero at the displayed precision, a leading minus sign is ignored. Affects
1 check (E11 display STE).
