# Pre-registered corpus (PREREG.md section 3): per-trial RMST differences with survRM2::rmst2 from two-arm survival data shipped
# with R (package survival), each stratum one "trial"; horizons tau1 = floor(tau_max), tau2 = round(tau_max / 2); probes P1-P7.
#   Rscript work/R/build_corpus.R <outdir>     (lane root; .libPaths gets lane Rlib first)
args <- commandArgs(TRUE); OUT <- if (length(args)) args[1] else 'work/out'
dir.create(OUT, showWarnings = FALSE, recursive = TRUE)
if (dir.exists('Rlib')) .libPaths(c(normalizePath('Rlib'), .libPaths()))
source(file.path(dirname(sub('^--file=', '', grep('^--file=', commandArgs(FALSE), value = TRUE))), 'versions.R'))
check_versions(); cat('Version check PASS:', paste(names(REQUIRED), installed_versions(), collapse = ', '), '\n')
suppressPackageStartupMessages({ library(survival); library(survRM2); library(jsonlite) })
g17 <- function(x) sprintf('%.17g', x)

ds <- list(
  veteran = list(unit = 'days', d = with(survival::veteran, data.frame(time, status, arm = as.integer(trt == 2), stratum = as.character(celltype)))),
  pbc = list(unit = 'days', d = with(subset(survival::pbc, !is.na(trt) & !is.na(stage)), data.frame(time, status = as.integer(status == 2), arm = as.integer(trt == 1), stratum = paste0('stage ', stage)))),
  colon = list(unit = 'days', d = with(subset(survival::colon, etype == 2 & rx %in% c('Obs', 'Lev+5FU')), data.frame(time, status, arm = as.integer(rx == 'Lev+5FU'), stratum = paste0('extent ', extent)))),
  gbsg = list(unit = 'days', d = with(survival::gbsg, data.frame(time = rfstime, status, arm = as.integer(hormon == 1), stratum = paste0('grade ', grade)))),
  rotterdam = list(unit = 'days', d = with(survival::rotterdam, data.frame(time = dtime, status = death, arm = as.integer(chemo == 1), stratum = paste0('size ', size)))),
  lung = list(unit = 'days', d = with(subset(survival::lung, !is.na(ph.ecog)), data.frame(time, status = as.integer(status == 2), arm = as.integer(sex == 2), stratum = paste0('ECOG ', ph.ecog)))),
  cgd = list(unit = 'days', d = with(subset(survival::cgd, enum == 1), data.frame(time = tstop, status, arm = as.integer(treat == 'rIFN-g'), stratum = paste0('center ', center)))),
  ovarian = list(unit = 'days', d = with(survival::ovarian, data.frame(time = futime, status = fustat, arm = as.integer(rx == 2), stratum = paste0('resid.ds ', resid.ds)))),
  retinopathy = list(unit = 'months', d = with(survival::retinopathy, data.frame(time = futime, status, arm = as.integer(trt == 1), stratum = as.character(type)))),
  myeloid = list(unit = 'days', d = with(survival::myeloid, data.frame(time = futime, status = death, arm = as.integer(trt == 'B'), stratum = paste0('sex ', sex))))
)

ledger <- list(); refusals <- list(); inputs <- list()
arm_rmst <- function(d, tau) {
  f <- rmst2(d$time, d$status, d$arm, tau = tau)
  a1 <- f$RMST.arm1$rmst; a0 <- f$RMST.arm0$rmst; u <- f$unadjusted.result
  list(rmst1 = unname(a1['Est.']), se1 = unname(a1['se']), rmst0 = unname(a0['Est.']), se0 = unname(a0['se']),
       udiff = unname(u[1, 'Est.']), ulo = unname(u[1, 'lower .95']), uhi = unname(u[1, 'upper .95']), tau = f$tau)
}
for (nm in names(ds)) {
  d <- ds[[nm]]$d; d <- d[is.finite(d$time) & !is.na(d$status) & !is.na(d$arm) & !is.na(d$stratum), ]
  strata <- sort(unique(d$stratum)); entered <- character(0); taumax <- c()
  for (s in strata) {
    x <- d[d$stratum == s, ]; n1 <- sum(x$arm == 1); n0 <- sum(x$arm == 0); e1 <- sum(x$status[x$arm == 1]); e0 <- sum(x$status[x$arm == 0])
    ok <- n1 >= 5 && n0 >= 5 && e1 >= 1 && e0 >= 1
    tm <- if (ok) tryCatch(rmst2(x$time, x$status, x$arm)$tau, error = function(e) NA_real_) else NA_real_
    ledger[[length(ledger) + 1]] <- list(dataset = nm, stratum = s, n1 = n1, n0 = n0, events1 = e1, events0 = e0,
      entered = ok && is.finite(tm), survRM2_default_tau = if (is.finite(tm)) g17(tm) else NULL,
      reason = if (!ok) 'fewer than 5 subjects or no event in an arm' else if (!is.finite(tm)) 'rmst2 failed at default tau' else '')
    if (ok && is.finite(tm)) { entered <- c(entered, s); taumax[s] <- tm }
  }
  if (!length(taumax) || any(!is.finite(taumax))) stop('builder: no valid follow-up limits for ', nm)
  tmax <- min(taumax); lim <- names(taumax)[which.min(taumax)]
  # P1: beyond follow-up of the limiting stratum -> survRM2 must refuse; the builder never emits a horizon above tmax
  x <- d[d$stratum == lim, ]; tbad <- 1.1 * tmax
  msg <- tryCatch({ rmst2(x$time, x$status, x$arm, tau = tbad); NA_character_ }, error = function(e) conditionMessage(e))
  refusals[[length(refusals) + 1]] <- list(dataset = nm, stratum = lim, tau = g17(tbad), tau_max = g17(tmax), refused = !is.na(msg), message = if (is.na(msg)) '' else msg)
  for (h in list(c('tau1', floor(tmax)), c('tau2', round(tmax / 2)))) {
    tau <- as.numeric(h[2]); if (!is.finite(tau) || tau <= 0 || tau > tmax) stop('builder: invalid horizon or beyond follow-up (fail-closed) ', nm)
    trials <- list()
    for (s in entered) {
      x <- d[d$stratum == s, ]
      ev_ok <- sum(x$status[x$arm == 1 & x$time <= tau]) >= 1 && sum(x$status[x$arm == 0 & x$time <= tau]) >= 1
      r <- if (ev_ok) tryCatch(arm_rmst(x, tau), error = function(e) NULL) else NULL
      if (is.null(r) || !(r$se1 > 0 && r$se0 > 0)) { ledger[[length(ledger) + 1]] <- list(dataset = nm, stratum = s, horizon = h[1], dropped = TRUE,
        reason = if (!ev_ok) 'no event before tau in an arm' else 'rmst2 failed or zero SE'); next }
      diff <- r$rmst1 - r$rmst0; se <- sqrt(r$se1^2 + r$se0^2)
      if (abs(diff - r$udiff) > 1e-12 * max(1, abs(diff)) || abs((r$uhi - r$ulo) / 2 - qnorm(0.975) * se) > 1e-10 * max(1, se))
        stop('survRM2 unadjusted difference inconsistent with arm-level values: ', nm, ' ', s)
      trials[[length(trials) + 1]] <- list(label = paste(nm, s), stratum = s, n1 = sum(x$arm == 1), n0 = sum(x$arm == 0),
        rmst1 = g17(r$rmst1), se1 = g17(r$se1), rmst0 = g17(r$rmst0), se0 = g17(r$se0), diff = g17(diff), se = g17(se),
        survRM2_diff = g17(r$udiff), survRM2_lo = g17(r$ulo), survRM2_hi = g17(r$uhi))
    }
    inputs[[length(inputs) + 1]] <- list(id = paste0(nm, '@', h[1]), dataset = nm, horizon = h[1], tau = g17(tau), unit = ds[[nm]]$unit, k = length(trials), trials = trials)
  }
}
# survRM2 package example (single trial; arm-level path and k = 1 refusal)
D <- rmst2.sample.data(); r <- arm_rmst(D, 10)
example <- list(id = 'survRM2-example@10', dataset = 'survRM2::rmst2.sample.data', horizon = 'tau=10', tau = '10', unit = 'years', k = 1,
  trials = list(list(label = 'rmst2.sample.data', rmst1 = g17(r$rmst1), se1 = g17(r$se1), rmst0 = g17(r$rmst0), se0 = g17(r$se0),
    diff = g17(r$rmst1 - r$rmst0), se = g17(sqrt(r$se1^2 + r$se0^2)), survRM2_diff = g17(r$udiff), survRM2_lo = g17(r$ulo), survRM2_hi = g17(r$uhi))))
msg <- tryCatch({ rmst2(D$time, D$status, D$arm, tau = 1.1 * max(D$time)); NA_character_ }, error = function(e) conditionMessage(e))
refusals[[length(refusals) + 1]] <- list(dataset = 'survRM2-example', stratum = '', tau = g17(1.1 * max(D$time)), tau_max = g17(rmst2(D$time, D$status, D$arm)$tau), refused = !is.na(msg), message = if (is.na(msg)) '' else msg)
# metadat screen for per-trial RMST data
db <- tools::Rd_db('metadat')
hits <- names(db)[vapply(db, function(rd) grepl('restricted mean|RMST', paste(as.character(rd), collapse = ' '), ignore.case = TRUE), logical(1))]
screen <- list(n_rd = length(db), hits = I(hits))
write_json(list(inputs = inputs, example = example, ledger = ledger, refusals = refusals, metadat_screen = screen,
  versions = as.list(installed_versions())), file.path(OUT, 'corpus.json'), auto_unbox = TRUE, pretty = TRUE, null = 'null')
cat(sprintf('CORPUS: %d inputs (%s); trials per input %s; P1 refusals %d/%d; metadat Rd files screened %d, RMST hits %d\n', length(inputs),
  paste(vapply(inputs, `[[`, '', 'id'), collapse = ' '), paste(vapply(inputs, `[[`, 0, 'k'), collapse = ','),
  sum(vapply(refusals, `[[`, NA, 'refused')), length(refusals), length(db), length(hits)))
