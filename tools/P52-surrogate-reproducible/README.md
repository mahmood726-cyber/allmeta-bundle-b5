# surrogate-reproducible

Validation archive for the allmeta `surrogate-validation/` web page (trial-level surrogate endpoint validation), commit
72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1, engine `shared/surrogate-v1.js`. The corrected engine is commit
a2d8eefb4e363c343bd72aac8c67705d9fc51583 on local branch `f1000/p52-surrogate` (not pushed).

The page takes one row per trial (label, surrogate effect, final effect, SE of the final effect) and reports: weighted
regression slope and intercept of the final effects on the surrogate effects (weights 1/SE^2), weighted R^2 ("naive"),
unweighted Pearson r, Cochran Q and I^2 of the final effects, a moment-corrected "adjusted" R^2 with a refusal rule,
the point at which the fitted line crosses a null final effect (labelled STE), and leave-one-out weighted R^2.

## One command

    Rscript --no-environ R/validate.R              # rebuilds the R reference, scores both captures, planted defects,
                                                   # worked example, checks expected/paper_values.json
    Rscript --no-environ R/validate.R --recapture  # also re-runs the page captures in Node.js and requires identical output

The worked-example input and the Monte Carlo table are regenerated separately:
`Rscript --no-environ R/worked_example.R` and `node harness/montecarlo.cjs app/fixed results/montecarlo.csv 1000`;
`R/paper_values.R` rewrites `expected/paper_values.json`.

Exit status 0 = GATE PASS. Version checks fail closed (R 4.6.0, metafor 5.2.1, Surrogate 3.4.3, jsonlite 2.0.0,
survival 3.8.6); packages are read from `../Rlib` or from the folder named in the environment variable `P52_RLIB`.
Node.js 24 is used for captures.

## Results

| | pre-registered rules | amended rules (A1, A2; post hoc) |
|---|---|---|
| original page (72fe82d) | 4,401 / 4,423 | 4,403 / 4,423 |
| corrected page (a2d8eef) | 4,412 / 4,423 | 4,423 / 4,423 |

Oracle self-checks (package against closed form, app-independent): 555 / 555. Planted defects (slope x (1 + 1e-8); one
configuration dropped; one configuration relabelled degenerate): 3 / 3 rejected. Worked example: 61 / 61 checks on both
pages. Numbers: `results/gate_counts.json`, `expected/paper_values.json`. The 11 checks that the corrected page fails
under the pre-registered rules are all oracle or comparison-rule artefacts removed by A1 and A2 (see PREREG).

## Defects found and corrected

1. **Zero variance of the surrogate effects.** The engine tested the determinant of the normal equations against exact
   zero; for identical surrogate effects the determinant is rounding residue, so the page reported slope 0.000,
   intercept 0, naive R^2 -2.43 and a leave-one-out range -4.02 to -1.11 instead of refusing (configuration E05).
2. **Constant final effects.** The weighted total sum of squares was tested against zero in the same way; the page
   reported naive R^2 -24.61 (E06).
Both share one root cause (degeneracy detected from floating-point residue); the fix is an exact `allEqual()` test in
the regression, R^2, Pearson and adjusted-R^2 guards. Tests: `tests/test_degenerate_inputs.py` (copied from the allmeta
branch; both failed on 72fe82d, pass on a2d8eef). Diff: `app/fix.patch`.

## Specification questions (not pass/fail; for the author)

1. **Adjusted R^2.** The page labels its moment formula "Daniels-Hughes / van Houwelingen". Neither reference uses this
   formula (Daniels & Hughes 1997: Bayesian bivariate model; van Houwelingen et al. 2002: bivariate random-effects
   meta-regression). The formula removes estimation error from the final effects only, uses unweighted variances, and
   ignores surrogate-side error and the within-trial correlation of the two estimation errors. It was checked only against
   its own printed definition. Descriptive Monte Carlo (`results/montecarlo.csv`, 1,000 sets per cell): with no true
   surrogacy (R^2_trial = 0) and k = 5 the mean adjusted R^2 among reported values was 0.33-0.39; with R^2_trial = 0.9 it
   was clipped at 1 in 2-75% of sets; correlated estimation errors (rho_w = 0.6) raised it in most cells.
2. **STE.** The page reports the point crossing -intercept/slope. The surrogate threshold effect of Burzykowski & Buyse
   (2006) is defined from the prediction limit of the regression.
3. **Refusal rule.** Q <= k - 1 refuses the adjusted R^2 and declares surrogacy "undetermined". In the worked example the
   rule fires (Q = 30.8 on 38 df) while the package's two-stage analysis reports R^2_trial = 0.92 (see below).

## Worked example (oncology): status pending licence decision

`R/worked_example.R` uses the `Ovarian` data shipped in Surrogate 3.4.3 (four trials of cyclophosphamide plus cisplatin
with or without adriamycin in advanced ovarian cancer; Ovarian Cancer Meta-Analysis Project 1991). The only licence found
is the package licence on its CRAN page, GPL-2 | GPL-3; there is no separate data licence and it is not CC BY, so whether
it may be used is an open decision. The data are generated from the installed package at run time and are not
redistributed. No CC BY trial-level PFS/OS data set with standard errors was found (candidates in PREREG section 7).

Centre-level log hazard ratios (Cox, Breslow ties) for PFS (surrogate) and OS (final), 39 of 50 centres (11 with fewer
than 3 patients in an arm). Page: k = 39, slope 0.940, naive R^2 0.909, Pearson r 0.948, Q 30.8 (df 38), I^2 0%,
adjusted R^2 refused, leave-one-out range 0.90-0.93. `Surrogate::TwoStageSurvSurv`: R^2_trial 0.918 (centre-size weights;
CI 0.867-0.969) and 0.899 unweighted. In 7 of the 39 centres the PFS and OS log hazard ratios are identical (every PFS
event was a death at the same time), which illustrates the correlation of estimation errors that a two-stage regression
does not remove. Observation on the package: `TwoStageSurvSurv` prints an exclusion note only for centres where both arms
have fewer than 3 patients (8 notes for 11 excluded centres).

## Layout

| path | content |
|---|---|
| PREREG.md | pre-registration (3 Nov 2026) and post-hoc amendments A1-A2 |
| app/original, app/fixed, app/SOURCE_SHA256, app/fix.patch | page and engine snapshots, hashes, diff |
| corpus/ | `corpus.json` (113 configurations: 96 synthetic, 17 edge/probe), `worked_example.json` |
| harness/ | `page.cjs` (loads the page's own scripts in a Node vm, drives #f-data and #btn-run), `run_app.cjs`, `montecarlo.cjs` |
| R/ | `build_corpus.R`, `oracle.R`, `compare.R`, `validate.R`, `worked_example.R`, `paper_values.R`, `common.R` |
| refs/ | R reference values (`oracle.json` amended, `oracle_prereg.json` as pre-registered, worked example) |
| captured/ | page outputs, original and corrected |
| results/ | per-check tables and summaries (amended and `-pre-registered`), self-checks, gate counts, Monte Carlo, worked example; `pre-registered/` = files of the first run (commit 5930ad2) |
| tests/test_degenerate_inputs.py | regression tests added to allmeta |
| MANIFEST.sha256, verify_archive.py | inventory and its checker |

## Limits

Validated: the quantities in PREREG section 1, through the page's own input box and button, against metafor,
Surrogate::TrialLevelMA and closed forms; 1e-9 relative tolerance. Not validated: the scatter plot, the toast and
accessibility scripts (not loaded by the harness), the clinical appropriateness of any surrogate, and individual-level
surrogacy. The page does not model surrogate-side estimation error or within-trial correlation, gives no confidence
interval for R^2_trial, and labels as weak or strong only through the adjusted R^2 threshold 0.7. Input rows are split on
commas, so a label containing a comma shifts the fields.

## Licences

Archive tooling: MIT (LICENSE). Surrogate, metafor: GPL (>= 2); their data are not redistributed.

Cite the validated source via the allmeta release <ALLMETA_RELEASE> (<ALLMETA_RELEASE_DOI>).
