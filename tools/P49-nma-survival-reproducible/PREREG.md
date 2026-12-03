# PREREG - paper 49 (non-proportional-hazards survival NMA) - written 2026-11-03, BEFORE any result

No app-versus-R comparison, and no execution of the app engine on any corpus case, had been run when this file was
committed. Source pinned: GitHub `mahmood726-cyber/allmeta` commit 72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1, web page
`nma-survival-nph/index.html`, which loads `shared/build-info.js`, `shared/nma-multiarm-v1.js` and
`shared/nma-survival-nph.js` (SHA-256 of each in `app/SOURCE_SHA256`). Any change after this commit is an amendment
(A1, A2, ...) below; amendments made after seeing results are labelled **post hoc** and both results are reported.

## What the page computes (from reading the source; nothing else is pre-registered)
- Input: arm-level rows `study, treatment, interval, events, person-time`; options model (`fe` | `re`) and continuity
  correction `cc` (default 0.5).
- Per study and interval, arms sorted by treatment name; arm log-hazard `log((events + cc) / person-time)` (cc is added to
  EVERY arm, not only to zero cells); contrast of each arm against the study's first arm, SE
  `sqrt(1/(e_arm + cc) + 1/(e_base + cc))`.
- Each interval is an independent contrast-based NMA fitted by `AlmNmaMultiarm.fit` (GLS; random effects: generalised
  DerSimonian-Laird tau^2 with multi-arm covariance tau^2/2). Reference = alphabetically first treatment of the interval.
- Reported per interval: reference, log-HR and SE of every other treatment, tau^2 (RE). Pooled table: for each treatment, an
  inverse-variance average of its interval log-HRs (`sum(w*y)/sum(w)`, SE `1/sqrt(sum w)`, w = 1/SE^2).
- Rendered: per-interval heading, log-HR and SE to 4 dp, HR and 95% CI (exp(logHR -/+ 1.959963984540054*SE)) to 3 dp.
- NOT computed (so not validated): fractional polynomials, RMST, survival curves, consistency/inconsistency statistics
  (the GLS engine computes Q internally but the page does not report it), ranking. The paper must not claim these.

## Hypotheses from reading the code (not yet executed; stated so they cannot be invented afterwards)
- H1. `buildContrasts` emits only the m-1 baseline contrasts of an m-arm study, while `AlmNmaMultiarm.fit` (like netmeta's
  chkmultiarm) requires all m(m-1)/2 comparisons. If so, every interval containing a 3+-arm trial is refused.
- H2. The pooled table averages each treatment's log-HR across intervals without checking that the intervals share a
  reference. If the network-wide reference is absent from an interval, that interval's effects are against another
  treatment but are pooled as if they were against the same one.

## Oracle (R 4.6.0; versions asserted fail-closed in `R/common.R`)
- netmeta 3.7.0 / meta 8.5.0, survival 3.8.6, jsonlite 2.0.0.
- Corpus IPD aggregation: `survival::survSplit` (events and person-time per study x arm x interval).
- Interval contrasts: `netmeta::pairwise(treat, event, time, studlab, sm = "IRR", incr = cc, method.incr = "all")`.
- Interval NMA: `netmeta::netmeta(..., common = TRUE, random = TRUE, method.tau = "DL", reference.group = <ref>)`;
  ref = alphabetically first treatment of the interval (the page's rule). FE quantities = `TE.common`, `seTE.common`;
  RE = `TE.random`, `seTE.random`, `tau2`. Where an interval network has df = 0, tau^2 is not estimable: the oracle value
  is tau^2 = 0 and RE effects = the common-effect values.
- Refusals (oracle rule, not netmeta output): an interval must be refused (no effects reported, a warning naming it) when its
  network is disconnected (`netconnection` n.subnets > 1) or when any contributing arm has events + cc = 0. A study x interval
  with fewer than 2 arms is dropped from that interval (not a refusal of the interval); an interval with no contrasts at all
  is not listed.
- Pooled oracle: for treatment t, inverse-variance average of the oracle's interval estimates of t versus the NETWORK-WIDE
  reference (alphabetically first treatment in the whole data set) over the intervals that are fitted and contain that
  reference; SE = 1/sqrt(sum w). This is the time-averaged log-HR the page describes; a pooled table without a stated
  reference is read as against one common reference.
- App-independent oracle self-checks (reported separately): S1 survSplit totals equal `survival::pyears` totals
  (events exact, person-time 1e-9); S2 pairwise contrasts equal a Poisson GLM fit (`glm(events+cc ~ arm + offset(log pt))`)
  per study x interval (1e-8: iterative fit); S3 netmeta common-effect estimates equal an explicit R GLS with the
  arm-level Poisson covariance (Var = v_x + v_base, Cov = v_base) (1e-9).

## Corpus (synthetic, built by `R/build_corpus.R`, seed fixed in the script; person-time written to 2 dp)
IPD simulated per arm from piecewise-exponential hazards with known interval log-HRs, administrative censoring at 24 months
plus uniform drop-out, aggregated by survSplit. Treatments A-D (A = reference) unless stated.
- C01 star, PH: B, C, D each vs A, two trials per comparison (k = 2 per comparison); intervals 0-6, 6-12, 12-24.
- C02 star, non-PH (log-HR changes sign over time); same design.
- C03 loop, PH: A-B x3, A-C x3, B-C x2, C-D x2, A-D x1.
- C04 loop, non-PH; same design.
- C05 multi-arm, PH: one 3-arm (A,B,C) and one 4-arm (A,B,C,D) trial plus 2-arm A-B, A-C, B-D, C-D trials.
- C06 multi-arm, non-PH, with between-trial heterogeneity (trial-level log-HR offsets, SD 0.25).
- C07 loop with heterogeneity (SD 0.3), four intervals 0-3, 3-6, 6-12, 12-24.
- C08 tau^2 = 0: hand-built counts in which every trial of a comparison is identical (Q = 0).
- C09 two treatments only, two trials.
- C10 disconnected: A-B trials and C-D trials only (every interval must be refused).
- C11 one trial contributes a single arm in interval 3 (that study x interval dropped, interval kept).
- C12 network-wide reference A absent from interval 3 (A trials end at 12 months; B-C, B-D, C-D trials continue).
- C13 an arm with zero events in interval 1: run with cc = 0.5 (fitted) and cc = 0 (interval 1 refused).
- C14 C03 data with cc = 0.1 and cc = 0.
- C15 the page's built-in example.
Every case is run with model fe and re (C13/C14 at each cc listed).

## Quantities and tolerances
- Per case x model x cc x interval: reference (exact), set of treatments reported (exact), log-HR and SE of each treatment,
  tau^2 (re): |app - R| / max(1, |R|) <= 1e-9 (all closed form / non-iterative in both).
- Pooled log-HR and SE per treatment: same tolerance; set of pooled treatments exact.
- Refusals: exact (interval absent from effects AND a warning naming it).
- Rendered strings (driven through the page's own textarea and Fit button in a simulated document): heading text, log-HR and
  SE (4 dp), HR and CI (3 dp) compared with R `sprintf` of the oracle value; a value within 1e-9 x max(1,|v|) of a rounding
  boundary is a tie: listed, not failed.

## Gate
`Rscript R/validate.R` prints N/N for the original page and for any corrected page; fixed must be N/N. Planted defects that
must each add failing checks: P1 one full-precision log-HR x (1 + 1e-8); P2 one case x model configuration dropped from
the capture; P3 one rendered SE string changed in its last digit.

## Descriptive (not gated)
Truth recovery: 400 seeded replicates of the C04 design (FE, cc = 0.5 and cc = 0): bias and 95% CI coverage of each
interval log-HR against the simulation truth, with Monte Carlo SE.

## Worked example
Candidate: Jansen JP. Network meta-analysis of survival data with fractional polynomials. BMC Med Res Methodol
2011;11:61 (doi:10.1186/1471-2288-11-61), licence stated as Creative Commons Attribution 2.0 on the article page; Table 1
gives deaths and patients at risk per 2-month period per arm for 7 second-line NSCLC trials (digitised KM curves).
Person-time per interval would be approximated as 2 x (n - r/2) months. Used only if the table can be transcribed
deterministically from the article; otherwise reported as not done.

## Amendments (all made 2026-11-03 after PREREG commit 4ef2b5d)
- **A1 (post hoc, harness).** The first capture of the original page stopped at page load: the simulated document gave every
  control an empty value, so the page's own run of its built-in example read cc = NaN. The harness now initialises each
  control from the page's HTML (`value="0.5"`, the `selected` option). No corpus, quantity, tolerance or oracle change.
- **A2 (post hoc, harness).** The page's Fit handler is called inside try/catch and an exception is recorded as `pageError`, so a
  crash is scored by the checks instead of aborting the capture. No quantity change.
- **A3 (post hoc, observation, not hypothesised).** H3: the page's `run()` dereferences `res.intervals[iv]` for every interval in
  `res.intervalIds`; a refused interval is absent from `res.intervals`, so the page throws a TypeError, leaves the output partial and
  never shows the warning. Observed in C05, C06, C10 and C13 (cc = 0). Corrected in the fixed page; the pre-registered rendered
  checks are unchanged.
- **A4 (post hoc, planted defect P1 target).** x(1+1e-8) changes a value by 1e-8|x|, which is below the pre-registered tolerance
  1e-9 x max(1,|R|) whenever |x| < 0.1, so P1 is applied to the first fitted interval log-HR with |logHR| >= 0.2 (C01, fe, cc 0.5,
  interval 1, treatment B). Chosen by rule in `R/validate.R`, not by inspecting which values fail.
- **A5 (post hoc, worked example).** Not done. The Jansen 2011 table could be read only through language-model summaries of the
  article XML (no deterministic transcription was available in this lane); two readings disagreed on one cell. A provisional run
  is kept outside the archive and no worked-example number is reported.
- **A6 (pre-specified detail).** Truth-recovery replicates use seed 49400 (`R/truth_mc.R`); not stated above.

## Results (2026-11-03; R 4.6.0, netmeta 3.7.0, meta 8.5.0, survival 3.8.6, jsonlite 2.0.0, Node.js v24.13.0)
Amendments A1-A4 do not change any pre-registered check, so the pre-registered and amended gates are the same numbers.
- Original page (allmeta 72fe82d): **1,792 of 2,164** checks. Failures: 306 multi-arm intervals refused (C05, C06; H1 confirmed),
  20 pooled values against a mixed reference (C12; H2 confirmed), 46 rendered checks after the page crash (C13 cc = 0; A3).
- Corrected page (branch f1000/p49-nmasurv, commits 21c9db5 engine, a181d17 page): **2,164 of 2,164**.
- Oracle self-checks: S1 12 of 12; S2/S3 92 of 92. Planted defects P1, P2, P3: 3 of 3 rejected.
- Largest relative error, corrected page: log-HR 6.8e-15, SE 9.7e-16, tau^2 6.4e-16, pooled 4.4e-15.
- Truth recovery (descriptive): `results/truth_recovery.csv`.
