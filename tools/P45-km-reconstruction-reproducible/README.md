# km-reconstruction-reproducible

Validation archive for paper 45: reconstructing pseudo individual patient data (pseudo-IPD) from published
Kaplan-Meier (KM) curves in a web page, checked against R `IPDfromKM`, plus a separate check of automated curve
extraction. **Reconstructed data are pseudo-IPD. Nothing here measures or claims IPD-level accuracy**; Gate 1 is
agreement between two implementations of the same algorithm (Guyot et al. 2012), Gate 2 is curve-extraction error.

- allmeta `km-reconstructor/` web page: original commit 72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1; corrected commit
  bd85c942b02f5ab5c6bc113629ca7e3184c0d9d2 on local branch `f1000/p45-km-reconstruction` (not pushed).
- kmcurve b33b683b905fd27e7d4a81c96550b3c9e3abfc91 and wasserstein ec7b9c8aa04f85e4f2d15cd0b55192bdb6cb28df (extractors).

## One command

    Rscript --no-environ R/validate.R              # rebuilds the IPDfromKM reference and requires it byte-identical,
                                                   # scores both page captures (Gate 1), runs the planted defects,
                                                   # re-scores Gate 2 from the captured extractor outputs, and checks
                                                   # every count against expected/paper_values.json
    Rscript --no-environ R/validate.R --recapture  # also re-runs both page captures in Node.js; output must be identical

Exit 0 = GATE PASS. Version checks fail closed (R 4.6.0, IPDfromKM 0.1.10, survival 3.8.6, jsonlite 2.0.0, dplyr 1.2.1);
packages are read from `../Rlib` or from the folder named in the environment variable `P45_RLIB`. Node.js 24 runs the page.
Gate 2 re-capture (optional): `python -I gate2/run_extractors.py . [close]` with numpy, scipy, PyMuPDF, pdfplumber, pillow.
Worked example: `python -I worked_example/trace.py .` then `Rscript --no-environ R/worked_example.R`.

## Results

| item | result | file |
|---|---|---|
| Gate 1, original page | **240/677** checks | results/checks-original.csv |
| Gate 1, corrected page | **677/677** checks | results/checks-fixed.csv |
| planted defects | pre-registered set 2/3 rejected; amended set (A1) 3/3 | results/gate_counts.json |
| Gate 2 X1 wasserstein vector extractor | 24/24 figures, 48/48 curves accurate (IAE <= 0.01), median IAE 0.0015 | results/gate2-summary.csv |
| Gate 2 X2 kmcurve vector extractor | 0/24 figures returned (pre-registered); 24/24 returned but 0/48 accurate under A2 | results/gate2*-summary.csv |
| Gate 2 X3 kmcurve raster path, supplied calibration | 24/24 figures, 0/48 accurate, median IAE 0.060 | results/gate2-summary.csv |
| Worked example (QUEST, CC BY 4.0) | events 460/384 vs published 467/389; HR 0.80 (0.70-0.92) vs 0.78 (0.68-0.90) | results/worked_example.csv |

Gate 1 corpus: IPDfromKM's own example data (Radiationdata, 4 configurations), 13 probes (no censoring, heavy censoring,
no at-risk table, tied/duplicated points, zero-event intervals, percent scale below 1%, negative time + spike, 4 points,
S = 0.5 plateau, at-risk table beyond the curve, first point below 1) and 40 seeded random configurations; 12 checks per
configuration (refusal, N, events, censored, event times, censoring times, events and censored per at-risk interval, KM
curve, median, KM engine and median engine on the IPDfromKM IPD) with counts exact and times/probabilities within 1e-9
relative to max(1, |R|). Details: PREREG.md.

## What was wrong with the original page, and what changed

The original page used a midpoint heuristic, not Guyot's algorithm (the page said so itself). On IPDfromKM's own example
data it gave 126 events and a median of 16.6 months (radio arm) where IPDfromKM gives 134 and 14.8; 103 / 30.25 vs 110 /
25.4 for the radioplus arm. Other defects: percent-scale points were rescaled one by one (a value <= 1 on a percent
curve was read as a proportion); the median took the first time with S <= 0.5 rather than survfit's midpoint rule on an
exact 0.5 plateau (4 of 58 median-engine checks); a 4-point input that IPDfromKM refuses was reconstructed. The page's KM
engine itself agreed with survfit on all 58 KM-engine checks. The corrected page (`app/fixed`, diff `app/fix.patch`) adds
`shared/km-guyot-v1.js`, a line-by-line port of IPDfromKM 0.1.10 `preprocess()` + `getIPD()`, makes it the default (the
heuristic remains an option), uses one scale per column, survfit's median, and shows refusals. The repository tests
added first (`tests/guyot_parity.test.cjs`, fixture script `tests/guyot-ipdfromkm.R`) failed 5/5 on the original page and
pass 5/5 on the correction. The page's existing Playwright spec asserted "events within 3 of the reported total"; with
IPDfromKM the reported total only sets censoring in the last at-risk interval, so that assertion encoded the heuristic
and was changed to require equality with IPDfromKM (see fix.patch).

## Gate 2 notes (extraction error only)

24 synthetic two-arm figures drawn by base R from known IPD (N 60/200/500, administrative or heavy censoring, 0-1 or
percent axis, with or without censoring marks), as vector PDF and 150-dpi PNG. Accuracy = mean absolute difference from
the true KM over 1000 grid times (IAE) <= 0.01; scorer controls: the true curve scores 48/48, the true curve + 0.02
scores 0/48. X1 had a constant offset of about 0.0015 in every curve. X2 found no x-axis tick labels in the
pre-registered figures because it only looks 14 pt below the axis (base R places them 19.5 pt below); with labels moved
closer (amendment A2) it calibrated every figure but merged or swapped the two arms (its arm-separation gap of 1.0 is
in percent units, and its legend identity was often attached to the wrong track). X3 tracked the curves correctly where
they were apart but lost or swapped tracks part-way (median IAE 0.06). Not run: OCR-based axis reading (wasserstein
easyocr, kmcurve Tesseract/RapidOCR), which did not fit this lane's size limits.

## Worked example

QUEST (Cheang et al., Nat Med 2024;30:2295-2302, CC BY 4.0; licence evidence and source figure in
`worked_example/source/`). Fig. 2a inset digitised by a colour tracer (amendment A3; the pre-registered X3 path is
also reported: 635 / 643 events, far from the published 467 / 389; cause not traced),
reconstructed by the corrected page with the printed numbers at risk; reconstruction identical to IPDfromKM on the same
coordinates. Reconstructed events 460 (placebo) and 384 (QLQX) vs published 467 and 389; Cox HR 0.80 (95% CI
0.70-0.92) vs published 0.78 (0.68-0.90); medians not reached, as published. Supplying the published totals as
`tot.events` did not change the result. This is one example, chosen by the pre-registered rule; it is pseudo-IPD.

## Limits

- Gate 1 shows the page reproduces IPDfromKM, not that Guyot's algorithm recovers the true IPD.
- The JavaScript port follows IPDfromKM (GPL-2) line by line; whether this is compatible with the allmeta MIT licence is
  an open question for the authors (see the lane report).
- Gate 2 figures are synthetic and drawn in one style (base R); journal figures vary more.
- PDF files in gate2/figures carry their creation date, so re-rendering does not give byte-identical PDFs; truth.json is
  deterministic and the scores are re-computed from the captured extractor outputs.

## Layout

| path | content |
|---|---|
| PREREG.md | pre-registration (2 Nov 2026) and amendments A1-A3 (all post hoc) |
| app/original, app/fixed, app/fix.patch, app/SOURCE_SHA256 | page snapshots from git blobs, the diff, source hashes |
| corpus/, refs/oracle.json | Gate 1 inputs and the IPDfromKM/survfit reference |
| harness/ | `page.cjs` (loads the page's own scripts in a Node vm), `run_app.cjs`, `run_one.cjs` |
| captured/ | page outputs (original, fixed) |
| gate2/ | figures (pre-registered and A2), truth, vendored extractor code with licences, captured extractions |
| worked_example/ | source figure + licence evidence, `trace.py`, digitised coordinates |
| R/ | `build_corpus.R`, `oracle.R`, `compare.R`, `validate.R`, `gate2_corpus.R`, `gate2_score.R`, `worked_example.R`, `common.R` |
| results/ | per-check tables, summaries, Gate 2 tables, worked example, gate counts |
| tests/ | repository tests added on the fix branch |
| expected/ | `paper_values.json` (gate counts + every headline number with its source file) |
| MANIFEST.sha256, verify_archive.py | inventory and its checker |
