# Restricted mean survival time (RMST) meta-analysis in the browser: validation against R (metafor, survRM2)

Validation archive for paper 37. Two pages that pool per-trial RMST differences at a stated horizon tau*:

- **Scope A** - allmeta `rmst-ma/` (`rmst-ma/index.html` + `shared/ma-core.js`), upstream https://github.com/mahmood726-cyber/allmeta,
  original at main `31e48df21ba12b1d69618417387714e5d897811b`, fixed at local branch `f1000/p37-rmst-ma` (commit recorded in
  `app/source-manifest.json`; not pushed or merged at archive build time).
- **Scope B** - the rmst-meta dashboard `rmst-meta.html`, upstream https://github.com/mahmood726-cyber/rmst-meta, original at master
  `d2f70cc4ecbcdc3328d6d1bfae1eb3595150b852`, fixed at local branch `f1000/p37-rmst-meta` (commit in `app/source-manifest.json`; not pushed).

Release: the next allmeta release (pending), <ALLMETA_RELEASE>; DOI <ALLMETA_RELEASE_DOI>.

## What is validated

RMST differences are pooled on their natural scale (months or days) by inverse variance, never as ratios, and every result
states its horizon tau*. Reference: **R 4.6.0, metafor 5.2-1** (`rma(..., method = REML/PM/DL/FE, test = "z")`; prediction interval
formed explicitly as mu +/- qt(0.975, k - 1) sqrt(tau2 + SE^2); scope-B HKSJ = `test = "adhoc"`; Q, p(Q); Egger `regtest(model = "lm",
predictor = "sei")`; leave-one-out REML) and **survRM2 1.0-4** for per-trial RMST (`rmst2`, arm RMST and SE; difference SE =
sqrt(se1^2 + se0^2), checked against survRM2's unadjusted difference). Plan, tolerances and every amendment: `docs/PREREG.md`
(A1-A5 before any result; A6 after the first gate result, disclosed).

Corpus (pre-registered): 10 two-arm survival datasets shipped with R `survival` (veteran, pbc, colon, gbsg, rotterdam, lung, cgd,
ovarian, retinopathy, myeloid), each stratum one "trial", two horizons each (tau1 = floor(tau_max), tau2 = round(tau_max/2)):
20 inputs, 58 trial rows, 19 poolable inputs (ovarian@tau2 has k = 1 and is a refusal check), plus probes: tau* beyond follow-up
(survRM2 refuses, 11/11), k = 1 refusal, malformed numbers, SE <= 0 / missing fields, identical effects, mixed horizons.
Worked example (amendment A1): six placebo-controlled phase III trials in previously treated metastatic colorectal cancer,
per-trial 12-month RMST differences for overall and progression-free survival, read from the forest plots of a CC BY 4.0 meta-analysis
(The Oncologist 2026, doi:10.1093/oncolo/oyag175; `data/worked_example_SOURCE.md`); SE derived from the published 95% CI.

Tolerances: |app - R| / max(1, |R|) <= 1e-9 for closed-form and downstream quantities; 1e-6 for iterative REML/PM tau2 alone; I2 on
the 0-1 scale 1e-9; counts, membership, refusals and displayed strings exact.

Results (`expected/paper_values.json`, read from the actual gate output):

| page | original | fixed |
|---|---|---|
| Scope A, allmeta rmst-ma | 4142/4484 | 4484/4484 |
| Scope B, rmst-meta | 2159/2912 | 2910/2912 |
| corpus and oracle-side checks | 51/51 | 51/51 |

(The worked example is included in these totals: scope A 494/494 original and fixed; scope B 140/168 original, 168/168 fixed.)
The 2 remaining scope-B checks are the Egger t and p of probe P6 (three identical effects): the regression residual is zero, so the
statistic is 0/0 and both R and the page return floating-point noise (R t = 0.673, page 0.364). Not fixed; listed as a limitation.
Planted defects on the fixed capture (scope A): D1 one mean perturbed by 1e-8 relative -> 4483/4484; D2 one configuration dropped
-> 4436/4437 (coverage failure); D3 one headline string altered -> 4483/4484. Each is rejected.

Defects found and fixed. Scope A: (1) `shared/ma-core.js` normal quantile (Acklam, ~1e-9) -> AS 241, CI limits off by up to 4.7e-8;
(2) `rmst-ma` parser accepted "1.2abc" and "0.4e" via parseFloat. Scope B: normal quantile; t quantile (4-decimal table,
Cornish-Fisher) and t CDF (bisection on it; Egger p off by up to 0.23); p(Q) by Wilson-Hilferty; prediction interval t(k-2), k >= 3;
REML I2 Q-based; mixed horizons pooled into one estimate; CSV parseFloat. Patches: `app/allmeta-fix.patch`, `app/rmst-meta-fix.patch`
(each a failing-test commit followed by the fix commit).

## Reproduce

Requirements: R 4.6.0 with exactly metafor 5.2.1, survRM2 1.0.4, survival 3.8.6, metadat 1.6.0, jsonlite 2.0.0; Node.js >= 18 (the gate
uses only Node built-ins); Python 3 and git for `verify_archive.py`. Set `R_ENVIRON_USER` to an empty file (`NUL` on Windows) and
`R_LIBS` to the libraries holding those versions. From the archive root:

```text
Rscript validate.R
python verify_archive.py
```

`validate.R` refuses on any version difference, SHA-256 checks the inventory (`SOURCE_SHA256.json`), rebuilds the corpus from the R
datasets and the worked-example inputs, regenerates the page inputs, refits every fit set with metafor (no archived fit reused;
must equal `results/reference.json` within 1e-12), runs the gate (`bench/compare.cjs`) on the archived page captures against the
fresh reference for the original pages, the fixed pages and the three planted defects, and requires every printed count to equal
`expected/paper_values.json`. An existing `.validate-work/` is refused. Re-capturing the pages (`bench/capture_a.cjs`,
`bench/capture_b.cjs`) needs linkedom 0.18.12 (`bench/package.json`, `npm ci` in `bench/`) and the app snapshots in `app/`.

## Limits

- The pages were run in Node with linkedom (a simulated DOM), loading their own scripts in page order; rendering in a browser is
  not part of this gate.
- The corpus "trials" are strata of single R datasets, chosen to exercise the arithmetic (k = 2-4 per input, effects in days and
  months); they are not a clinical meta-analysis. The worked example uses SEs derived from 2-decimal CIs, so it reproduces the
  published pooled values only to their printed precision (PFS REML lower limit 1.4157 vs printed 1.41; I2 25.57% vs 25.49%).
- Per-trial RMST comes from survRM2 on the full IPD; reconstruction of IPD from published Kaplan-Meier curves is out of scope.
- P6 Egger (0/0) remains failing in the fixed scope-B count (see above).
- Scope-B prediction interval convention changed to t(k-1) (Cochrane Handbook v6.5); the original page's t(k-2) values are counted
  as failures against that pre-registered convention.
