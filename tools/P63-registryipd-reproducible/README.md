# registryipd-reproducible

Validation archive for paper 63, "Registry-native survival pseudo-IPD from ClinicalTrials.gov results tables": the
registry-ipd web pages reconstruct survival pseudo individual-patient data (pseudo-IPD) from the structured results
tables that ClinicalTrials.gov / AACT post (Kaplan-Meier estimate time points, N, total events, hazard ratio), without
digitising a figure. **Reconstructed data are pseudo-IPD. Nothing here measures or claims IPD-level accuracy.** Gate 1
is agreement between the pages' estimators and R on the same rows; Gate 2 is agreement between two implementations of
Guyot et al. (2012); Gate 3 is a trace of the manuscript's numbers.

- registry-ipd (GitHub `mahmood726-cyber/registry-ipd`): original commit 19d0426066c60f0d709efa73884c1068426a4b19
  (`upstream/` is a `git archive` of it; `app/original/` holds the two web pages and their scripts); corrected commit
  ae4a5911b2b4b59036b1726dc4ed3a8e4293fb9e on local branch `f1000/p63-registryipd` (not pushed; `app/fixed/`,
  `app/fix.patch`, `tests/p63_fixes.spec.js`).
- Two web pages ship the engine: `index.html` (loads `src/engine.js`; the GitHub Pages page) and
  `dist/registry-ipd.html` (offline web page made by `build.js`, scripts inlined). Both are scored.

## One command

    Rscript --no-environ R/validate.R              # rebuilds the corpus and the R reference (must be identical to the
                                                   # committed refs/oracle.json), scores the four page captures (Gate 1),
                                                   # Gate 2, the planted defects, the Gate 3 re-run comparison, the
                                                   # committed-export check and the PAPER.md trace, and checks every
                                                   # count against expected/paper_values.json
    Rscript --no-environ R/validate.R --recapture  # also re-runs the four page captures in Node.js; output must be identical
    Rscript --no-environ R/validate.R --rerun      # also re-runs the repository's validation scripts for Gate 3

Exit 0 = GATE PASS. Version checks fail closed (R 4.6.0, survival 3.8.6, IPDfromKM 0.1.10, quadprog 1.5.8, KMsurv 0.1.6,
asaur 0.50, boot 1.3.32, jsonlite 2.0.0); packages are read from `../Rlib` or from the folder named in `P63_RLIB`.
Node.js 24 runs the pages. Worked example: `node harness/worked_example.cjs app/fixed/index.html
results/worked_example_ipd.json` then `Rscript --no-environ R/worked_example.R`.

## Results (3 Nov 2026)

| item | result | file |
|---|---|---|
| Gate 1, original `index.html` | **8,004/8,093** checks (89 step medians fail) | results/gate1-original-index.csv |
| Gate 1, original `dist/registry-ipd.html` | **7,995/8,093** (the same 89 medians + 9 Cox fits) | results/gate1-original-dist.csv |
| Gate 1, corrected pages (both) | **8,093/8,093** | results/gate1-fixed-*.csv |
| oracle self-checks (QP closed form vs `quadprog::solve.QP`) | 70/70 | results/oracle-selfchecks.csv |
| planted defects | pre-registered set 3/4 rejected (P1 moved S = 0.0909 by 9.1e-10, below TOL); amended set (A2, post hoc) 4/4 | results/gate_counts.json |
| Gate 2, engine Guyot vs IPDfromKM (exact agreement, reported) | events 8/109 arms, censored 8/109, median 46/109; two-arm HR ratio median 1.066 (24/54 trials within 5%, 46/54 within 20%, max 2.29) | results/gate2-*.csv |
| Gate 3, re-run of the repository's own scripts on rebuilt data | goldstandard 32/32 rows; goldstandard_uncertainty 17/17; uncertainty_calibration 17/17; tierb_validation 15/15; goldstandard_cr **0/3**; sensitivity_anchors **0/7**; headtohead **0/25**; titman_qp and advanced_estimators cannot run without the TCGA rows | results/gate3-rerun.csv |
| Gate 3, committed export | manifest HR = R Cox on the committed rows for 876/886 comparisons; 2 comparisons have an empty arm | results/gate3-manifest-hr.csv |
| PAPER.md trace, 69 numbers | **R 7, C 40, W 19, U 3** (first run, before the A4 script correction: R 1, C 47, W 17, U 4) | results/trace.csv |
| repository tests | `npm test` 31/31 original and corrected; `validate/verify_headlines.js` 33/33 both; new `tests/p63_fixes.spec.js` 3/5 on the original (2 fail), 5/5 corrected | (lane logs) |
| worked example (RADIANT-4, NCT01524783) | see below | results/worked_example.csv |
| fresh `git archive` copy (outside the lane), copy commit f7c50086ffd9769f5347df6a21303965b9c2ebed | `validate.R --recapture --rerun`: corpus and oracle rebuilt identical, 4 recaptures identical, all counts MATCH, GATE PASS, exit 0; verify_archive 370 files, 0 problems | results/fresh_copy_validate.log |

Gate 1 covers 886 comparisons of the committed registry pseudo-IPD (KM curve, step median, interpolated median, RMST
per arm, Cox log-HR: 7,974 checks), 106 QP reconstructions against the R specification and 13 Aalen-Johansen
configurations. TOL = 1e-9 relative to max(1, |R|); Cox 1e-7 absolute (PREREG).

## Defects found and corrected (branch `f1000/p63-registryipd`, not pushed)

* **D1 KM step median on an exact S = 0.5 plateau** (both pages; 89 of 1,772 arm medians). `survfit` returns the
  midpoint between the plateau start and the next drop (the start if it never drops again); the engine returned the
  start. Used by the self-audit median check, the Tier B envelope and `validate/pubmed_median_validation.js`. The
  repository's own test pinned the old value (2 where R gives 3 on its four rows); the assertion was corrected.
  Failing tests 2edc0fc, fix ae4a591.
* **D2 stale offline page.** `dist/registry-ipd.html` did not contain the engine of the same commit (the 19d0426 fixes,
  including the Cox divergence guard, were never rebuilt into it). On 9 comparisons the offline page returned a
  divergent log-HR of about +-30 (HR about 1e13 or 0) where R gives a finite ridge-stabilised value. Rebuilt with the
  repository's own `build.js` in ae4a591; a test now fails if the page and `src/engine.js` differ.

Not changed (reported for decision): the committed registry export (`dist/pseudo_ipd/`,
`realipd/pseudo_ipd_manifest.json`) holds the same 9 divergent HRs (stored as 0 or about 1e13), one HR that does not
match its own rows (NCT01574716 comparison 245: 0.898 vs 0.884) and two comparisons with an empty arm reported as HR 1;
it was made with the stale engine and cannot be regenerated here (needs the AACT snapshot). Several committed result
files are not reproduced by the pinned scripts (goldstandard_cr, sensitivity_anchors, headtohead): they predate later
engine or configuration changes.

## Gate 2 in one sentence

The engine's Guyot reconstruction (PAPER.md: "a faithful port of Guyot's iterative inverse-KM") does not reproduce
IPDfromKM's Guyot implementation event-for-event on the same inputs, including the 20 synthetic benchmark trials with
full at-risk tables (0/40 arms); the engine also re-splits events to the posted total, which IPDfromKM applies only in
its last interval. Two-arm HRs agree to a median 6.6%.

## PAPER.md trace (W and U items)

W (19): C04 28 adequately-sized datasets (data: 29; section 4 says 29); C13 1.04 (28/29) (data: 1.03); C15 and C53
interval width ~2.3x (data: 2.46); C19/C55 e(3) = 1.40 (committed file; the pinned script gives 1.37 on its 17 current
datasets); C25/C45 registry-vs-published agreement ~80% (committed: 6/8 = 75%); C38 QP 1.05 (data: 1.06 all, 1.04
at >=100/arm); C41 RADIANT-4 (below); C47 15/25 within 20% (data: 17/29); C49 TCGA-LUAD 2.65 -> 2.67 is the
censoring-informed value (curve-only 2.70); C52 bfeed is not the worst case (cbio_kirp 2.41; cbio_coadread 1.83 at
>=100/arm); C56/C57 head-to-head 0.148 vs 0.139 and 0.041 vs 0.148 (committed file; the pinned engine gives 0.042 vs
0.059 and 0.037 vs 0.042 on 31 datasets); C58 real raster pipeline 1.09 (9/10), 1.30 (p90 18.7x) (committed: n = 42,
1.09 (31/42), curve-only 1.42, p90 4.46); C59 curve-only ~12% (15% at >=100/arm); C60 ~1.5 (1.558, 1.551, 1.51);
C69 Tier B failures 40-58% (smallest 37.9%).
U (3): C10 RMST ~2% (no per-arm RMST error is stored for the gold standard); C40 "83 -> 94%" within the registry CI;
C66 "~36% of registered trials never publish results" (no source in the repository).
Also recorded: `diabetic` and `retinopathy` are the same DRS data, so "51 datasets" are 50 distinct ones; the
"heavily-censored TCGA" set has 14 cohorts in one place and 12 or 20 in others; C18 (aidssi AJ within 6 pp) holds on
re-run but the committed 6.0 pp is not reproduced (3.4 pp); C54 (colon ~1 pp) holds on re-run (0.6/0.7 pp) but not
in the committed file (1.6 pp).

## Worked example (real registry data)

RADIANT-4 (NCT01524783), as bundled in `examples/examples.js`: a ClinicalTrials.gov results record (US federal
government work); only the record's KM points, N and HR are used. The bundled total events (107/77) were derived by the
repository's harvester from participant-flow withdrawals, not posted as an event count.

| reconstruction | events | HR (R coxph, 95% CI) | median (interpolated), months |
|---|---|---|---|
| default (QP, used when total events are present) | 106 / 77 | 0.577 (0.429-0.776) | 10.3 / 3.9 |
| Guyot | 107 / 77 | 0.477 (0.355-0.640) | 16.9 / 4.3 |
| anchor-exact | 107 / 77 | 0.469 (0.350-0.630) | 16.9 / 4.0 |
| registry record | 107 / 77 (harvester) | 0.48 (0.35-0.67) | 0.5-crossing of the posted curve 10.5 / 3.9 |

PAPER.md gives "reconstructed HR 0.47-0.48 ... median 11/4": the HR matches the curve-only methods, not the QP default
the paper describes, and the Guyot/anchor-exact medians are far from the posted curve (re-splitting to 107 events moves
the curve). The published values (Yao et al. 2016) are not in an openly licensed source here and were not checked. The
ClinicalTrials.gov terms page was not read in this lane (no ClinicalTrials.gov access was allowed): decision item.

## Comparison with the KM-reconstruction paper (paper 45)

Paper 45 validates a web page that reconstructs pseudo-IPD from a digitised published KM figure plus its at-risk table
(oracle IPDfromKM, exact agreement). Here the input is the ClinicalTrials.gov results table: KM-estimate time points,
N and sometimes totals; AACT holds no structured number-at-risk rows, so the Guyot step runs with N at time 0 only and
the event/censoring split is under-identified. Same estimator family, different data source, different oracle question.

## Layout

| path | content |
|---|---|
| PREREG.md | pre-registration and amendments A1 (before any gate count), A2-A4 (post hoc) |
| app/original, app/fixed, app/fix.patch | the two web pages and their scripts, original and corrected; SOURCE_SHA256 |
| upstream/ | `git archive` of registry-ipd 19d0426 (validation scripts, committed results, committed pseudo-IPD) |
| corpus/ | `c2_inputs.json` (109 reconstruction inputs), `aj_inputs.json`, `gold_configs.json`, `gold_sources.csv` |
| harness/ | `page.cjs` (loads a page's scripts in a Node vm), `run_app.cjs`, `worked_example.cjs`, `rerun.cjs`, `splice.cjs`, `rerun_compare.cjs` |
| R/ | `build_corpus.R`, `oracle.R`, `compare.R`, `validate.R`, `worked_example.R`, `common.R` |
| refs/oracle.json, captured/ | R reference values; page captures (original/fixed x index/dist) |
| results/ | per-check tables, Gate 2, Gate 3 re-run outputs (`rerun/`), trace, worked example, gate counts |
| trace/ | `claims.csv` (69 numbers, committed with the PREREG), `trace.cjs` |
| tests/p63_fixes.spec.js | the regression tests added to registry-ipd |
| expected/paper_values.json | every number used in the paper, with its file |
| MANIFEST.sha256, verify_archive.py | inventory and its checker |

`work/` (true patient-level data rebuilt from CRAN packages and the repository) is created by `validate.R` and is not
part of the archive. Limits: no IPD-level accuracy is measured; the 20 cBioPortal cohorts are not re-computed;
`upstream/` reproduces the repository as committed, including local absolute paths in its harvest scripts and in
`realipd/census_full_aact.json`; the repository has no LICENSE file although it states MIT.
