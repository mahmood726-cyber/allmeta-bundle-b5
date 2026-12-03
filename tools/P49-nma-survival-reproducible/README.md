# nma-survival-reproducible

Validation archive for the allmeta web page `nma-survival-nph/` (commit 72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1): a
piecewise-exponential network meta-analysis for time-to-event outcomes when hazards are not proportional. Follow-up is split
into intervals; within each interval the arm log-hazard is log((events + cc)/person-time) and each interval is fitted as its
own contrast-based NMA (`shared/nma-multiarm-v1.js`, GLS; random effects with generalised DerSimonian-Laird tau^2 and
multi-arm covariance tau^2/2). The page reports interval-specific log hazard ratios and an inverse-variance average across
intervals. It does not fit fractional polynomials, RMST or survival curves, and it does not report consistency statistics.

## One command

    Rscript --no-environ R/validate.R              # rebuilds the corpus (must be byte-identical) and the R reference
                                                   # (netmeta per interval, several minutes, about 400 MB), scores both
                                                   # captures, runs the planted defects, checks expected/paper_values.json
    Rscript --no-environ R/validate.R --no-oracle  # scores against the committed refs/oracle.json
    Rscript --no-environ R/validate.R --recapture  # also re-runs both page captures in Node.js; output must be identical

Exit status 0 = GATE PASS. Version checks fail closed: R 4.6.0, netmeta 3.7.0, meta 8.5.0, survival 3.8.6, jsonlite 2.0.0
(an extra library folder can be named in the environment variable `P49_RLIB`). Captures used Node.js v24.13.0.

## Result (2 164 pre-registered checks; amendments A1-A6 in PREREG.md change no check)

| | checks passed |
|---|---|
| original page (72fe82d) | 1 792 of 2 164 |
| corrected page (branch `f1000/p49-nmasurv`) | 2 164 of 2 164 |
| oracle self-checks S1 / S2+S3 (app-independent) | 12 of 12 / 92 of 92 |
| planted defects (P1 log-HR x (1+1e-8); P2 one configuration dropped; P3 one rendered SE digit) | 3 of 3 rejected |

By category and by case: `results/table1.csv`, `results/failure_attribution_by_case.csv`. Largest relative error of the
corrected page against netmeta: 6.8e-15 (`results/max_relerr_fixed.csv`).

## Defects found and corrected (allmeta branch `f1000/p49-nmasurv`, local, not pushed)

1. Multi-arm trials (d75060a test, 21c9db5 fix). `buildContrasts` passed only the m-1 baseline contrasts of an m-arm trial; the
   GLS engine (like netmeta) requires all m(m-1)/2 comparisons and refused the interval. Every interval containing a 3- or 4-arm
   trial was refused (C05, C06: 306 checks). Now all pairwise contrasts are passed; their variances are sums of independent arm
   variances, so the engine recovers the shared-arm covariance exactly (and tau^2/2 in random effects), matching netmeta.
2. Pooled table against mixed references (21c9db5). When the network-wide reference (alphabetically first treatment) is absent
   from an interval, that interval's effects are against another treatment but were averaged with the others (C12: 20 checks).
   Such an interval is now reported but not pooled, with a warning naming it.
3. Page crash on a refused interval (a181d17). `run()` dereferenced a missing interval result and threw, leaving the output
   partial and the warning unshown (C05, C06, C10, C13 with cc = 0; 46 rendered checks in C13). A refused interval is now skipped
   in the tables and named in the note.

`app/fix.patch` is the diff original -> corrected for the two changed files; `app/SOURCE_SHA256` pins the original snapshot.

## Corpus and oracle

15 synthetic cases (34 case x model x cc configurations, 665 arm x interval rows) built by `R/build_corpus.R` from individual
patient data simulated with known interval hazard ratios and aggregated with `survival::survSplit`: star and loop networks, PH
and non-PH, a 3-arm and a 4-arm trial, between-trial heterogeneity, k = 2 per comparison, tau^2 = 0, two treatments only, a
disconnected network (must be refused), a single-arm trial-interval, a reference absent from a later interval, a zero-event arm
(cc = 0.5 fitted, cc = 0 refused), alternative cc values and the page's built-in example. Oracle (`R/oracle.R`):
`netmeta::pairwise(sm = "IRR", incr = cc, method.incr = "all")` and `netmeta::netmeta(method.tau = "DL")` per interval,
reference = the interval's alphabetically first treatment; pooled = inverse-variance average of the netmeta estimates against
the network-wide reference. Self-checks: S1 survSplit vs `survival::pyears`; S2 pairwise contrasts vs a Poisson GLM; S3 netmeta
common effect vs an explicit R GLS with the arm-level covariance.

Truth recovery (descriptive, not gated; `R/truth_mc.R`, `results/truth_recovery.csv`): 400 replicates of the non-PH loop
network, corrected engine, common effect: 95% CI coverage 0.930-0.970 across 9 interval x treatment cells (Monte Carlo SE about
0.01); largest absolute bias 0.029 with cc = 0.5 and 0.023 with cc = 0.

## Harness

`harness/page.cjs` loads the page's own scripts in page order in a Node vm context with a minimal document (controls initialised
from the page's HTML); `harness/run_app.cjs` types each corpus case into the page's textarea, sets model and cc, calls the
page's Fit button handler, and records the engine result the page used (pass-through wrapper, full precision) and the rendered
tables. Not loaded: `../hub/shared/a11y-landmarks.js` (UI only) and the stylesheet.

## Limits

- Statistical model as implemented by the page: Poisson / piecewise-exponential approximation with Var = 1/(events + cc),
  intervals treated as independent, cc added to every arm (not only to zero cells), DerSimonian-Laird tau^2 per interval.
  These are validated as implemented, not endorsed; DL is known to be biased for small k.
- No consistency (loop / design-by-treatment) statistics are reported by the page, so none were validated.
- Interval labels are sorted as strings ("10" before "2"); this affects display order only.
- Worked example: not done (PREREG A5). A candidate with an open licence statement and interval data exists (Jansen 2011,
  BMC Med Res Methodol 11:61, CC BY 2.0, Table 1), but its numbers could not be transcribed deterministically in this lane.

## Licences

Archive tooling: MIT (LICENSE). The page snapshot in `app/` is from allmeta and keeps that repository's licence. All corpus data
are synthetic and generated by the scripts here.

Cite the validated source via the allmeta release <ALLMETA_RELEASE> (<ALLMETA_RELEASE_DOI>).
