# Builds corpus/corpus.json for Gate 1 (reconstruction parity).  Deterministic: every random element is seeded.
# Families: C1 = IPDfromKM's own example data (Radiationdata, as in ?getIPD / ?preprocess / ?survreport);
#           PR = hand-specified probes; RG = seeded random grid; K = KM-engine probes (IPD given directly).
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite); library(survival); library(IPDfromKM) })
RNGkind("Mersenne-Twister", "Inversion", "Rejection")

configs <- list()
add <- function(id, family, desc, curve_t, curve_s, scale, trisk, nrisk, totalpts = NULL, tot_events = NULL, truth = NULL) {
  stopifnot(length(curve_t) == length(curve_s))
  curve_txt <- paste(num15(curve_t), num15(curve_s), sep = ", ", collapse = "\n")
  if (is.null(trisk)) { risk_txt <- paste0("0, ", totalpts) } else risk_txt <- paste(num15(trisk), num15(nrisk), sep = ", ", collapse = "\n")
  configs[[id]] <<- list(id = id, family = family, description = desc, scale = scale,
    curve_txt = curve_txt, risk_txt = risk_txt,
    trisk = if (is.null(trisk)) NULL else as.numeric(trisk), nrisk = if (is.null(nrisk)) NULL else as.numeric(nrisk),
    totalpts = totalpts, tot_events = tot_events,
    tot_events_txt = if (is.null(tot_events)) "" else as.character(tot_events),
    truth = truth)
}

## ---- digitisation simulator: corners of the true KM step function, thinned, with digitiser noise ----
corners <- function(time, status, tmax) {
  f <- survfit(Surv(time, status) ~ 1)
  ev <- f$n.event > 0
  te <- f$time[ev]; sa <- f$surv[ev]
  sb <- c(1, head(sa, -1))
  list(t = te, before = sb, after = sa, last = if (length(sa)) tail(sa, 1) else 1, tmax = tmax)
}
digitise <- function(time, status, tmax, M, noise_t, noise_s, scale = "prop") {
  cc <- corners(time, status, tmax)
  k <- max(1, ceiling(2 * length(cc$t) / M))
  keep <- seq(1, length(cc$t), by = k)
  tt <- c(0, rep(cc$t[keep], each = 2), tmax)
  ss <- c(1, as.vector(rbind(cc$before[keep], cc$after[keep])), cc$last)
  if (noise_t > 0) tt[-1] <- tt[-1] + rnorm(length(tt) - 1, 0, noise_t)
  if (noise_s > 0) ss[-1] <- ss[-1] + rnorm(length(ss) - 1, 0, noise_s)
  tt <- pmax(0, round(tt, 3)); ss <- pmin(1, pmax(0, round(ss, 4)))
  if (scale == "percent") ss <- round(100 * ss, 2)
  list(t = tt, s = ss)
}
at_risk <- function(time, trisk) sapply(trisk, function(u) sum(time >= u))
sim_ipd <- function(N, shape, scale_w, cens_U, admin) {
  et <- rweibull(N, shape, scale_w)
  ct <- if (is.finite(cens_U)) runif(N, 0, cens_U) else rep(Inf, N)
  ct <- pmin(ct, admin)
  data.frame(time = round(pmin(et, ct), 3), status = as.integer(et <= ct))
}

## ---- C1: IPDfromKM example data (Radiationdata), exactly as the package examples call it ----
rd <- Radiationdata
add("C1_radio_nrisk", "C1", "Radiationdata$radio, trisk/nrisk as in ?getIPD example 1 (maxy = 100)",
    rd$radio$V1, rd$radio$V2, "percent", rd$trisk[seq_along(rd$nrisk.radio)], rd$nrisk.radio)
add("C1_radio_totalpts", "C1", "Radiationdata$radio, totalpts = 213 only, as in ?getIPD example 2",
    rd$radio$V1, rd$radio$V2, "percent", NULL, NULL, totalpts = 213)
add("C1_radioplus_nrisk", "C1", "Radiationdata$radioplus, trisk/nrisk as in ?survreport example",
    rd$radioplus$V1, rd$radioplus$V2, "percent", rd$trisk[seq_along(rd$nrisk.radioplus)], rd$nrisk.radioplus)
add("C1_radioplus_totalpts", "C1", "Radiationdata$radioplus, totalpts = 211 only",
    rd$radioplus$V1, rd$radioplus$V2, "percent", NULL, NULL, totalpts = 211)

## ---- PR: probes ----
set.seed(4501)   # PR01 no censoring
x <- data.frame(time = round(rexp(200, 0.05), 3), status = 1L); tm <- max(x$time)
d <- digitise(x$time, x$status, tm, 80, 0, 0); tr <- seq(0, floor(tm / 10) * 10, by = 10)
add("PR01_no_censoring", "PR", "N=200, no censoring at all, exact corners", d$t, d$s, "prop", tr, at_risk(x$time, tr), tot_events = 200L, truth = x)

set.seed(4502)   # PR02 heavy censoring (~60%)
x <- sim_ipd(300, 1, 35, 30, 30); d <- digitise(x$time, x$status, 30, 60, 0.02, 0.002); tr <- seq(0, 30, by = 5)
add("PR02_heavy_censoring", "PR", sprintf("N=300, uniform censoring, %d%% censored", round(100 * mean(x$status == 0))), d$t, d$s, "prop", tr, at_risk(x$time, tr), truth = x)
add("PR02b_heavy_censoring_totev", "PR", "PR02 data with the true total events supplied", d$t, d$s, "prop", tr, at_risk(x$time, tr), tot_events = sum(x$status), truth = x)

add("PR03_no_risk_table", "PR", "PR02 data, no at-risk table (N at time 0 only)", d$t, d$s, "prop", NULL, NULL, totalpts = 300L, truth = x)
add("PR03b_no_risk_table_totev", "PR", "PR02 data, no at-risk table, total events supplied", d$t, d$s, "prop", NULL, NULL, totalpts = 300L, tot_events = sum(x$status), truth = x)

set.seed(4504)   # PR04 tied times + duplicate rows
x <- sim_ipd(150, 1.2, 25, 60, 36); d <- digitise(x$time, x$status, 36, 400, 0, 0); tr <- seq(0, 36, by = 6)
dup <- c(5, 6, 20)
add("PR04_tied_times_duplicates", "PR", "exact corners (every drop = two points at one time) plus 3 duplicated rows",
    c(d$t, d$t[dup]), c(d$s, d$s[dup]), "prop", tr, at_risk(x$time, tr), truth = x)

set.seed(4505)   # PR05 zero events in two whole at-risk intervals
x <- rbind(data.frame(time = round(runif(40, 0, 17.5), 3), status = 1L),
           data.frame(time = round(runif(20, 18.5, 29.5), 3), status = 0L),
           data.frame(time = round(runif(30, 30.5, 45), 3), status = 1L),
           data.frame(time = rep(48, 30), status = 0L))
d <- digitise(x$time, x$status, 48, 200, 0, 0); tr <- seq(0, 48, by = 6)
add("PR05_zero_event_intervals", "PR", "no events in [18,24) and [24,30), censoring only there", d$t, d$s, "prop", tr, at_risk(x$time, tr), truth = x)

set.seed(4506)   # PR06 percent scale with survival below 1%
x <- data.frame(time = round(rexp(150, 0.15), 3), status = 1L); x$status[x$time > 30] <- 0L; x$time <- pmin(x$time, 30)
d <- digitise(x$time, x$status, 30, 120, 0, 0, scale = "percent"); tr <- seq(0, 30, by = 5)
add("PR06_percent_tail_below_1", "PR", "survival in percent, tail values at or below 1%", d$t, d$s, "percent", tr, at_risk(x$time, tr), truth = x)

set.seed(4507)   # PR07 negative time + an upward spike (digitiser artefacts)
x <- sim_ipd(180, 1, 30, 50, 40); d <- digitise(x$time, x$status, 40, 70, 0.02, 0.003); tr <- seq(0, 40, by = 8)
i <- 30; tt <- c(-0.3, d$t[1:i], d$t[i] + 0.001, d$t[(i + 1):length(d$t)]); ss <- c(1, d$s[1:i], min(1, d$s[i] + 0.06), d$s[(i + 1):length(d$s)])
add("PR07_negative_time_and_spike", "PR", "a point at t=-0.3 and one upward spike of +0.06", tt, ss, "prop", tr, at_risk(x$time, tr), truth = x)

add("PR08_too_few_points", "PR", "only 4 digitised points (IPDfromKM requires at least 5)",
    c(0, 5, 10, 15), c(1, 0.8, 0.6, 0.5), "prop", c(0, 10), c(50, 30))

set.seed(4509)   # PR09 KM exactly 0.5 on a plateau (median convention)
x <- data.frame(time = c(1:50, 50 + 0.5 * (1:50)), status = 1L)
d <- digitise(x$time, x$status, 75, 400, 0, 0); tr <- seq(0, 75, by = 15)
add("PR09_exact_half_plateau", "PR", "N=100 no censoring, exact corners; S=0.5 exactly on [50,50.5)", d$t, d$s, "prop", tr, at_risk(x$time, tr), tot_events = 100L, truth = x)

set.seed(4510)   # PR10 at-risk table extends beyond the last digitised point (endpts branch)
x <- sim_ipd(200, 1, 30, Inf, 60); d <- digitise(x$time, x$status, 60, 80, 0, 0)
keep <- d$t <= 40; tr <- seq(0, 60, by = 10)
add("PR10_risk_table_beyond_curve", "PR", "curve truncated at t=40, at-risk table to t=60", d$t[keep], d$s[keep], "prop", tr, at_risk(x$time, tr), truth = x)

set.seed(4511)   # PR11 curve does not start at (0, 1)
x <- sim_ipd(120, 0.8, 20, 40, 36); d <- digitise(x$time, x$status, 36, 60, 0, 0); tr <- seq(0, 36, by = 6)
add("PR11_start_below_one", "PR", "first digitised point (0, 0.97): (0,1) is prepended by preprocess", c(0, d$t[-1]), c(0.97, d$s[-1]), "prop", tr, at_risk(x$time, tr), truth = x)

## ---- RG: random grid (40 configurations) ----
for (r in 1:40) {
  set.seed(45000 + r)
  N <- sample(c(50, 100, 250, 500), 1); shape <- sample(c(0.7, 1, 1.5), 1)
  cU <- sample(c(Inf, 90, 40), 1); M <- sample(c(30, 60, 120), 1)
  ns <- sample(c(0, 0.002, 0.005), 1); scale <- sample(c("prop", "percent"), 1)
  x <- sim_ipd(N, shape, 24, cU, 48)
  d <- digitise(x$time, x$status, 48, M, ns * 10, ns, scale = scale); tr <- seq(0, 48, by = 6)
  te <- if (r %% 2 == 0) sum(x$status) else NULL
  add(sprintf("RG%02d", r), "RG", sprintf("N=%d shape=%g censorU=%s M=%d noise=%g scale=%s totev=%s", N, shape, cU, M, ns, scale, if (is.null(te)) "no" else te),
      d$t, d$s, scale, tr, at_risk(x$time, tr), tot_events = te, truth = x)
}

## ---- K: KM-engine probes (IPD supplied directly; only Q10/Q11 apply) ----
kprobes <- list(
  K1_exact_half = data.frame(time = 1:100, status = 1L),
  K2_ties_mixed = data.frame(time = c(2, 2, 2, 2, 2, 3, 3, 5, 5, 5, 7, 8, 8, 9, 9, 9),
                             status = c(1, 1, 1, 0, 0, 1, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1)))

dir.create("corpus", showWarnings = FALSE)
out <- list(built_with = list(R = paste(R.version$major, R.version$minor, sep = "."), IPDfromKM = as.character(packageVersion("IPDfromKM")),
            survival = as.character(packageVersion("survival"))),
            configs = unname(configs), kprobes = lapply(names(kprobes), function(n) list(id = n, ipd = kprobes[[n]])))
writeLines(toJSON(out, auto_unbox = TRUE, digits = NA, dataframe = "columns", null = "null", na = "null"), "corpus/corpus.json")
cat(sprintf("corpus: %d configurations (%s) + %d KM-engine probes\n", length(configs),
    paste(names(table(sapply(configs, `[[`, "family"))), table(sapply(configs, `[[`, "family")), sep = "=", collapse = " "), length(kprobes)))
