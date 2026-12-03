# Descriptive (not gated): truth recovery of the page engine over 400 seeded replicates of the C04 design.
#   Rscript --no-environ R/truth_mc.R build      -> corpus/mc_rows.json
#   node harness/run_mc.cjs app/fixed corpus/mc_rows.json captured/mc_fixed.json
#   Rscript --no-environ R/truth_mc.R summarise  -> results/truth_recovery.csv
source("R/common.R"); check_versions()
suppressPackageStartupMessages({ library(survival); library(jsonlite) })
source("R/sim.R")
mode <- commandArgs(TRUE)[1]
NREP <- 400
LOOP <- list(c("A", "B"), c("A", "B"), c("A", "B"), c("A", "C"), c("A", "C"), c("A", "C"),
             c("B", "C"), c("B", "C"), c("C", "D"), c("C", "D"), c("A", "D"))
if (identical(mode, "build")) {
  set.seed(49400)
  reps <- lapply(seq_len(NREP), function(r) {
    ipd <- do.call(rbind, lapply(seq_along(LOOP), function(i) sim_trial(sprintf("t%02d", i), LOOP[[i]], 200, CUT3, BASEH3, TH_NPH)))
    ag <- aggregate_ipd(ipd, CUT3)
    data.frame(study = ag$study, treatment = ag$treatment, interval = as.character(ag$interval), events = ag$events,
               ptime = as.numeric(sprintf("%.2f", ag$ptime)))
  })
  writeLines(toJSON(list(seed = 49400, cc = list(0.5, 0), reps = reps), dataframe = "rows", auto_unbox = TRUE, digits = NA), "corpus/mc_rows.json")
  cat("built", NREP, "replicates\n")
} else if (identical(mode, "summarise")) {
  mc <- fromJSON("captured/mc_fixed.json", simplifyVector = FALSE)
  out <- NULL
  for (cc in names(mc$results)) for (iv in as.character(1:3)) for (t in c("B", "C", "D")) {
    est <- sapply(mc$results[[cc]], function(r) r$intervals[[iv]]$effects[[t]]$logHR)
    se <- sapply(mc$results[[cc]], function(r) r$intervals[[iv]]$effects[[t]]$se)
    th <- TH_NPH[t, as.integer(iv)]
    cov <- mean(abs(est - th) <= Z975 * se)
    out <- rbind(out, data.frame(cc = cc, interval = iv, treatment = t, truth = th, n = length(est),
      mean_est = mean(est), bias = mean(est) - th, mc_se_bias = sd(est) / sqrt(length(est)), empirical_sd = sd(est),
      mean_se = mean(se), coverage95 = cov, mc_se_coverage = sqrt(cov * (1 - cov) / length(est))))
  }
  write.csv(out, "results/truth_recovery.csv", row.names = FALSE)
  print(out, digits = 3)
}
