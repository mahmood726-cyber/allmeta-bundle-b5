# metafor 5.2-1 reference for every fit set (PREREG.md section 2).
#   Rscript work/R/reference.R <fitsets.json> <reference.json>
# Per fit set (yi, sei as %.17g strings): rma(method = REML/PM/DL/FE, test = "z") with tight controls; explicit t(k-1) PI;
# test = "adhoc" and "knha" for REML and DL; Q, p(Q); Egger regtest (k >= 3); leave1out on the REML fit.
args <- commandArgs(TRUE)
if (dir.exists('Rlib')) .libPaths(c(normalizePath('Rlib'), .libPaths()))
source(file.path(dirname(sub('^--file=', '', grep('^--file=', commandArgs(FALSE), value = TRUE))), 'versions.R'))
check_versions(); cat('Version check PASS:', paste(names(REQUIRED), installed_versions(), collapse = ', '), '\n')
suppressPackageStartupMessages({ library(metafor); library(jsonlite) })
g17 <- function(x) if (is.null(x) || length(x) == 0) NULL else sprintf('%.17g', x)
CON <- list(threshold = 1e-12, maxiter = 10000, stepadj = 0.5, tol = .Machine$double.eps^0.75, tau2.max = 1e10)  # tau2.max: PREREG A4
sets <- fromJSON(args[1], simplifyVector = FALSE)
warn <- 0L
# PREREG A5: metafor's REML Fisher-scoring threshold is ABSOLUTE; at tau2 ~ 1e5 (days^2) a 1e-12 change is below one ulp, so
# the fit can never converge. REML is therefore run to a RELATIVE threshold 1e-12 * max(1, tau2): a pilot fit (threshold 1e-8)
# gives t0; if t0 > 1 the fit is repeated with threshold 1e-12 * t0 started at t0. For t0 <= 1 the control is exactly CON.
nscaled <- 0L; loodiff <- 0; loona <- 0L
fitone <- function(yi, sei, method, test = 'z') {
  con <- CON
  if (method == 'REML') {
    t0 <- rma(yi = yi, sei = sei, method = 'REML', control = modifyList(CON, list(threshold = 1e-8)))$tau2
    if (t0 > 1) { con$threshold <- 1e-12 * t0; con$tau2.init <- t0; nscaled <<- nscaled + 1L }
  }
  withCallingHandlers(rma(yi = yi, sei = sei, method = method, test = test, control = con), warning = function(w) { warn <<- warn + 1L; invokeRestart('muffleWarning') })
}
res <- lapply(sets, function(s) {
  yi <- as.numeric(unlist(s$yi)); sei <- as.numeric(unlist(s$sei)); k <- length(yi)
  if (length(sei) != k || k < 2L || any(!is.finite(yi)) || any(!is.finite(sei)) || any(sei <= 0)) stop('Invalid fit set: ', s$id)
  out <- list(id = s$id, k = k, fits = list())
  for (m in c('REML', 'PM', 'DL', 'FE')) {
    f <- fitone(yi, sei, m)
    if (f$k != k) stop('rma dropped rows: ', s$id)
    e <- list(mu = g17(f$beta[1]), se = g17(f$se), ciLo = g17(f$ci.lb), ciHi = g17(f$ci.ub), tau2 = g17(f$tau2), I2 = g17(f$I2),
              Q = g17(f$QE), pQ = g17(f$QEp), k = f$k)
    if (m != 'FE') {
      tq <- qt(0.975, k - 1); h <- tq * sqrt(f$tau2 + f$se^2)
      e$piLo <- g17(f$beta[1] - h); e$piHi <- g17(f$beta[1] + h)
      p <- predict(f); e$predict_z_piLo <- g17(p$pi.lb); e$predict_z_piHi <- g17(p$pi.ub)
    }
    if (m %in% c('REML', 'DL')) {
      a <- fitone(yi, sei, m, 'adhoc'); kn <- fitone(yi, sei, m, 'knha')
      e$adhoc <- list(se = g17(a$se), ciLo = g17(a$ci.lb), ciHi = g17(a$ci.ub))
      e$knha <- list(se = g17(kn$se), ciLo = g17(kn$ci.lb), ciHi = g17(kn$ci.ub))
    }
    if (m == 'REML') {
      # PREREG A6 (post-result): each leave-one-out fit is refitted with fitone() so it gets the same relative REML threshold
      # (A5); metafor's leave1out() reuses the full-data control and returned NA when an omitted-study subset had a large tau2.
      # Where leave1out() is finite the two must agree (recorded as loo_vs_leave1out_maxdiff).
      if (k >= 2) {
        l <- suppressWarnings(leave1out(f))
        e$loo <- lapply(seq_len(k), function(i) {
          g <- fitone(yi[-i], sei[-i], 'REML')
          if (is.finite(l$estimate[i])) loodiff <<- max(loodiff, abs(g$beta[1] - l$estimate[i]) / max(1, abs(l$estimate[i])),
            abs(g$ci.lb - l$ci.lb[i]) / max(1, abs(l$ci.lb[i])), abs(g$ci.ub - l$ci.ub[i]) / max(1, abs(l$ci.ub[i])))
          else loona <<- loona + 1L
          list(mu = g17(g$beta[1]), ciLo = g17(g$ci.lb), ciHi = g17(g$ci.ub), I2 = g17(g$I2)) })
      }
      if (k >= 3) {
        rt <- regtest(fitone(yi, sei, 'FE'), model = 'lm', predictor = 'sei', ret.fit = TRUE)
        b <- coef(rt$fit); bs <- sqrt(diag(vcov(rt$fit)))
        # metafor 5.2-1 fits lm(yi ~ X - 1) on its model matrix: coefficients are named Xintrcpt (effect at sei = 0) and Xsei
        # (the Egger bias coefficient, whose t test regtest reports). PREREG A3.
        if (!identical(names(b), c('Xintrcpt', 'Xsei'))) stop('unexpected regtest fit coefficients: ', paste(names(b), collapse = ','))
        if (abs(unname(b['Xsei'] / bs['Xsei']) - rt$zval) > 1e-12 * max(1, abs(rt$zval))) stop('regtest t is not the Xsei t statistic')
        e$egger <- list(intercept = g17(unname(b['Xsei'])), interceptSE = g17(unname(bs['Xsei'])), slope = g17(unname(b['Xintrcpt'])),
                        slopeSE = g17(unname(bs['Xintrcpt'])), t = g17(rt$zval), df = rt$dfs, p = g17(rt$pval))
      }
    }
    out$fits[[m]] <- e
  }
  out
})
write_json(list(reference = res, control = lapply(CON, g17), reml_relative_threshold_fits = nscaled, loo_vs_leave1out_maxdiff = g17(loodiff), leave1out_na = loona, warnings = warn, versions = as.list(installed_versions())), args[2], auto_unbox = TRUE, pretty = TRUE, null = 'null')
cat(sprintf('REFERENCE: %d fit sets x 4 methods (+adhoc/knha for REML, DL; LOO; Egger); R warnings %d; REML relative-threshold fits %d; leave1out NA %d; LOO refit vs leave1out max diff %.3g\n', length(res), warn, nscaled, loona, loodiff))
