# Simulation and aggregation helpers shared by build_corpus.R and truth_mc.R (no random numbers drawn at source time).
CUT3 <- c(0, 6, 12, 24); CUT4 <- c(0, 3, 6, 12, 24)
BASEH3 <- c(0.06, 0.05, 0.04); BASEH4 <- c(0.07, 0.06, 0.05, 0.04)
TH_PH  <- rbind(A = c(0, 0, 0), B = rep(-0.3, 3), C = rep(-0.5, 3), D = rep(0.2, 3))
TH_NPH <- rbind(A = c(0, 0, 0), B = c(-0.6, -0.1, 0.4), C = c(-0.2, -0.4, -0.6), D = c(0.3, 0, -0.3))
TH4    <- rbind(A = rep(0, 4), B = c(-0.5, -0.3, 0, 0.2), C = c(0, -0.2, -0.4, -0.4), D = c(0.2, 0.2, 0, 0))

# piecewise-exponential event times by inversion of the cumulative hazard (hazard of the last interval continues)
rpwexp <- function(n, cuts, h) {
  E <- rexp(n); H0 <- c(0, cumsum(h * diff(cuts)))
  j <- pmin(findInterval(E, H0), length(h))
  cuts[j] + (E - H0[j]) / h[j]
}
# one trial: arms (sorted by the caller), n per arm, true log-HR matrix th (treatment x interval, vs A),
# re_sd = SD of a trial-level offset on every arm except the trial's first arm, fu = max follow-up per arm
sim_trial <- function(study, arms, n, cuts, baseh, th, re_sd = 0, fu = NULL) {
  bh <- baseh * exp(rnorm(1, 0, 0.2))
  if (is.null(fu)) fu <- setNames(rep(max(cuts), length(arms)), arms)
  u <- setNames(c(0, rnorm(length(arms) - 1, 0, re_sd)), arms)
  do.call(rbind, lapply(arms, function(a) {
    h <- bh * exp(th[a, ] + u[[a]])
    T <- rpwexp(n, cuts, h); C <- pmin(fu[[a]], runif(n, 0, 40))
    data.frame(study = study, treatment = a, time = pmin(T, C), status = as.integer(T <= C))
  }))
}
aggregate_ipd <- function(ipd, cuts) {
  sp <- survSplit(Surv(time, status) ~ study + treatment, data = ipd, cut = cuts[-c(1, length(cuts))],
                  episode = "interval", start = "tstart", end = "tstop")
  ag <- aggregate(cbind(events = status, ptime = tstop - tstart) ~ study + treatment + interval, data = sp, FUN = sum)
  ag[order(ag$study, ag$interval, ag$treatment), ]
}
