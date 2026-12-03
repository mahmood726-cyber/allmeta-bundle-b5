# PREREG - paper 45 (Kaplan-Meier reconstruction) - written 2 Nov 2026, BEFORE any result

No app-versus-oracle comparison, no oracle run on the corpus and no extractor run has been made when this file is
committed. Inputs are pinned: allmeta main 72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1 (`km-reconstructor/index.html`,
`shared/km-fusion-v1.js`), kmcurve master b33b683b905fd27e7d4a81c96550b3c9e3abfc91, wasserstein master
ec7b9c8aa04f85e4f2d15cd0b55192bdb6cb28df. Any later change to this file is an amendment (A1, A2, ...) with date, reason
and whether it was made before or after a result was seen (post hoc). Pre-registered and amended results are both reported.

## 0. Source check (done before this file)
- allmeta `km-reconstructor/`: runnable engine in the page's inline script (`parseCurve`, `parseRisk`, `reconstruct`,
  `kmFromIPD`, `medianSurvival`, `run`). The page describes its own method as "a simplified Guyot-style heuristic -
  events are placed at curve-point midpoints, not the full iterative product-limit reconciliation". Its existing test
  (`hub/shared/tests/km-reconstructor-parity.spec.mjs`) checks one synthetic exponential case against IPDfromKM with
  bands (median within 3, events within 20); that is the "formula-only" parity named in the plan notes.
- kmcurve: runnable Python engine (`ipd_km_pipeline/vector_km.py`, `raster_km.py`, `guyot.py`, `manual_calibration.py`).
- wasserstein: runnable Python engine (`vector_km_extractor.py`, `raster_km_extractor.py`, `faithful_guyot.py`).
- No source holds only outputs.

## 1. Gate 1 - reconstruction parity (web page vs IPDfromKM)
**System under test**: the km-reconstructor web page, its own scripts loaded in Node.js as the page loads them
(`harness/page.cjs`; UI-only hub scripts a11y-landmarks/results-export/chart-export-auto are not loaded), a fresh page per
configuration, driven through its own text areas `#curve`, `#risk`, `#tot-events` and its own `run()` (the Reconstruct
button handler). Captured: the page's `IPD` array (time, event), its `_lastKM` summary, and the page's own `kmFromIPD()` and
`medianSurvival()`.
**Oracle**: R 4.6.0, IPDfromKM 0.1.10 `preprocess()` then `getIPD(armID = 1, tot.events)` (the package's implementation
of Guyot et al. 2012), with `maxy = 100` for percent data and `totalpts` when there is no at-risk table; then
`survival::survfit` (3.8.6) on the reconstructed IPD (KM curve; median = `summary(fit)$table["median"]`). R parses the
same text the page receives. A configuration on which IPDfromKM stops with an error (or runs > 120 s) is an oracle refusal.
**Corpus** (`R/build_corpus.R`, seeded, fixed now): 
- C1 (4): IPDfromKM's own example data `Radiationdata` - arms radio and radioplus, each with the package's trisk/nrisk and
  with totalpts only (213 / 211), exactly as in the package examples.
- PR (13 probes): no censoring (PR01); heavy censoring with and without total events (PR02, PR02b); no at-risk table with
  and without total events (PR03, PR03b); tied times + duplicated rows (PR04); zero events in two whole at-risk intervals
  (PR05); percent scale with tail values <= 1% (PR06); negative time + an upward spike (PR07); 4 points only (PR08, IPDfromKM
  refuses); S exactly 0.5 on a plateau (PR09); at-risk table extending beyond the last point (PR10, IPDfromKM's endpts
  branch); first point (0, 0.97) (PR11). Digitised coordinates are corners of the true KM step function, thinned, with
  seeded digitiser noise where stated.
- RG (40): seeded random grid (N 50/100/250/500; Weibull shape 0.7/1/1.5; censoring none/U(0,90)/U(0,40); 30/60/120
  points; noise 0/0.002/0.005 survival; proportion or percent; total events supplied in even-numbered configurations).
- K (2): KM-engine probes with IPD given directly (1..100 all events, S = 0.5 exactly on [50, 51); ties of events and
  censorings at the same time).
**Quantities per configuration** (`R/compare.R`): Q0 refusal agreement (always); if the oracle did not refuse: Q1 N; Q2
events; Q3 censored; Q4 sorted event times; Q5 sorted censoring times; Q6 events per at-risk interval; Q7 censored per
at-risk interval (intervals [trisk_j, trisk_j+1), assigned identically to both IPDs in R); Q8 the page's KM curve on its
own IPD vs survfit on the IPDfromKM IPD (step functions on the union of jump times); Q9 the page's median vs survfit's;
Q10 the page's KM engine applied to the IPDfromKM IPD vs survfit; Q11 the page's median engine on the IPDfromKM IPD vs
survfit. K probes: Q10 and Q11. Total checks = 12 x (non-refused configurations) + 1 x (refused) + 4.
**Tolerance**: counts exact; times and survival probabilities within 1e-9 relative to max(1, |R|). Justification:
Guyot/IPDfromKM is deterministic given its inputs (integer rounding, no iteration to convergence, no random numbers), so a
faithful implementation must agree to floating-point rounding; 1e-9 leaves room only for operation-order differences.
Medians: both NA (not reached) counts as agreement.
**Pass**: N/N. Anything else is reported as the exact count, never as a pass. Report: original-page count and, if the page
is corrected (local branch `f1000/p45-km-reconstruction`, failing test first), the corrected-page count.
**Planted defects** (on the capture that is reported; each must ADD failing checks): P1 one reconstructed event time
multiplied by (1 + 1e-8); P2 one configuration dropped from the capture; P3 one event status flipped to censored.
**Expected outcome, stated now**: the original page is a different algorithm (midpoint heuristic), so most Q1-Q9 checks
are expected to fail; the KM engine checks Q10/Q11 test the page's KM and median code independently of reconstruction.

## 2. Gate 2 - automated curve extraction (separate; extraction error, not IPD accuracy)
**Corpus** (`R/gate2_corpus.R`, seeded, fixed now): 24 synthetic two-arm trials = N per arm {60, 200, 500} x censoring
{administrative only at the horizon, heavy uniform} x y-axis {0-1, 0-100%} x censoring marks {absent, present}. True IPD
simulated (Weibull), true KM per arm = survfit. Each trial rendered by base R graphics as (a) a vector PDF (colour curves
blue3 = "Control", red3 = "Experimental", in-plot legend, tick labels, numbers-at-risk table under the axis) and (b) a PNG
at 150 dpi (same plot; legend moved outside the plot box). Pixel positions of the axis ticks are recorded from the device.
**Extractors** (each repo's own code, pinned commits):
- X1 wasserstein `vector_km_extractor.extract_vector_km(pdf)` (axis calibration from tick text, curves by colour, roles
  from the legend);
- X2 kmcurve `vector_km.extract_km_from_pdf(pdf, 0, n_arms = 2, monotone = "decreasing")` (panel detection, tick-text
  calibration, arm separation, legend identity); value divided by 100 for percent axes, as the repo's `pdf_to_ipd`
  requires the caller to state;
- X3 kmcurve raster path on the PNG: `raster_km.detect_plot_box` (automatic), calibration from the recorded tick pixels
  (the repo's 2-click mode, `manual_calibration.axis_from_clicks`), then `dark_curve_cloud`, `column_curve_points`,
  `calibrate_points`, `vector_km.separate_arms` and monotone clipping exactly as in `raster_km.raster_to_ipd`.
- Not run (stated as scope limits): wasserstein raster path (needs easyocr/torch) and the OCR calibration of kmcurve
  (needs Tesseract/RapidOCR) - neither is installable within this lane's size limits.
**Arm pairing**: by the extractor's own label (X1 role 0/1, X2 identity text containing control/experimental). If the
extractor gives no usable label, positional pairing (upper curve = true arm with higher mean survival on the grid) and the
curve is counted as identity-unresolved. X3 has no labels: always positional.
**Metric per curve**: grid of 1000 equally spaced times on [0, T], T = min(x-axis maximum, last follow-up of that arm);
extracted curve as a right-continuous step function (minimum survival at tied times, S = 1 before the first point);
IAE = mean |S_extracted - S_true| on the grid. Curve **accurate** if IAE <= 0.01. Also reported (descriptive): max error,
error at 25/50/75% of T, median-time error / T.
**Denominators**: 24 figures, 48 curves per extractor; a failure to return a figure or an arm counts in the denominator
as not accurate. Reported: figures returned k/24, arms returned k/48, identity resolved k/48, accurate k/48, by stratum.
**Scorer controls** (namespace `__control_*`, never in any denominator): the true KM corners scored as an extractor must
give 48/48 accurate with IAE < 1e-3; the true curve shifted by +0.02 must give 0/48 accurate.

## 3. Worked example (real data)
A cardiology randomised trial KM figure taken only from an article whose licence page I have read and which is CC BY (or
equivalent open licence). Selection: the first candidate found that (i) is CC BY, (ii) shows a two-arm KM figure with a
numbers-at-risk table, (iii) reports events per arm and an HR (and medians if reached). Curves digitised with the X3 path
(calibration points read from the figure), reconstructed with the corrected page (or the original if not corrected), and
reconstructed events per arm, medians and the Cox HR (R `coxph` on the two pseudo-IPD arms) compared descriptively with
the published values. The reconstructed data are pseudo-IPD; no IPD-level accuracy is claimed. If no article qualifies,
this is reported and no example is substituted.

## Amendments
- **A1 (2 Nov 2026, post hoc - after the first planted-defect run).** Pre-registered P1 multiplies the *first* event time of
  the target configuration by (1 + 1e-8). In C1_radio_nrisk that time is 0.00274, so the change (2.7e-11) is below the
  absolute floor of the tolerance (1e-9 x max(1, |R|)) and P1 was NOT rejected. Amended P1 perturbs the *largest* event time
  of the same configuration instead. Both are reported (pre-registered set 2/3 rejected; amended set 3/3); only the
  amended set gates. The target configuration rule (first configuration that neither side refuses and that has an event)
  is unchanged.
- **A2 (2 Nov 2026, post hoc - after the Gate 2 run).** X2 (kmcurve vector) returned no figure on all 24 pre-registered
  PDFs. Root cause (traced, not assumed): `vector_km.calibrate_panel` accepts x tick labels only within 14 pt below the
  x-axis line (`x_band = 14.0`); base R graphics centres them 19.5 pt below, so calibration fails and the panel is
  skipped. A secondary corpus `gate2/figures_close` re-renders the same 24 trials (same seeds and IPD) with the x tick
  labels 0.2 lines from the axis (`mgp = c(3, 0.2, 0)`, `tcl = -0.2`); all three extractors are re-run on it. The
  pre-registered result (X2 0/24 figures) stands and is reported first; the secondary result is a sensitivity analysis.
- **A3 (2 Nov 2026, post hoc - before the worked-example numbers were seen, after Gate 2 showed X3 0/48 accurate).**
  The worked example is digitised by a colour tracer (`worked_example/trace.py`: per pixel column, median row of red /
  blue pixels inside the inset axes; calibration from the tick marks located in the image). The pre-registered X3 path
  is run on the same inset with the same calibration and reported alongside. The pre-registered "Fig. with numbers at
  risk" criterion is met by Fig. 2a (numbers at risk printed under panel a); the inset (y 0-0.4) is used for resolution,
  with the at-risk table of panel a.
