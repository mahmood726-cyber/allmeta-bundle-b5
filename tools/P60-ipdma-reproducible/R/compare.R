# Scores one page capture against the R reference (PREREG sections 4-5).
ITER2 <- c("REML", "ML", "PM")
num1 <- function(x) if (is.null(x)) NA_real_ else as.numeric(x)

compare <- function(cap, ref, corpus) {
  rows <- list()
  add <- function(category, item, quantity, tier, app, r, bucket = "gated") {
    rows[[length(rows) + 1]] <<- data.frame(category = category, item = item, quantity = quantity, tier = tier,
      app = num1(app), ref = num1(r), stringsAsFactors = FALSE, bucket = bucket)
  }
  # per-study estimates (one set per dataset, captured under REML without HKSJ)
  for (d in corpus$two_stage) {
    rs <- ref$studies[[d$id]]; as <- cap$studies[[d$id]]
    for (i in seq_along(rs)) {
      a <- if (!is.null(as) && length(as) >= i && identical(as[[i]]$study, rs[[i]]$study)) as[[i]] else NULL
      add("two_stage_study", paste(d$id, rs[[i]]$study), "yi", "T1", a$yi, rs[[i]]$yi)
      add("two_stage_study", paste(d$id, rs[[i]]$study), "vi", "T1", a$vi, rs[[i]]$vi)
    }
  }
  for (cf in corpus$configs) {
    r <- ref$two_stage[[cf$id]]; a <- cap$two_stage[[cf$id]]
    hk <- isTRUE(cf$hksj); iter <- cf$method %in% ITER2
    q <- if (hk) c("est", "se", "ci_lb", "ci_ub", "pval", "pi_lb", "pi_ub")
         else c("est", "se", "ci_lb", "ci_ub", "pval", "tau2", "I2", "H2", "Q", "QEp", if (cf$method != "FE") c("pi_lb", "pi_ub"))
    for (qq in q) {
      tier <- if (!iter || qq %in% c("Q", "QEp")) "T1" else "T2"
      add(if (hk) "two_stage_hksj" else "two_stage", cf$id, qq, tier, a[[qq]], r[[qq]])
    }
  }
  for (d in corpus$lmm) {
    r <- ref$lmm[[d$id]]; a <- cap$lmm[[d$id]]
    b <- if (isTRUE(r$stable)) "gated" else "no_stable_reference"
    for (qq in c("est", "se", "ci_lb", "ci_ub", "pval", "tau1sq", "tau0sq", "cov01", "sigma2", "pi_lb", "pi_ub"))
      add("one_stage_lmm", d$id, qq, "T3", a[[qq]], r[[qq]], b)
  }
  for (d in corpus$glmm) {
    r <- ref$glmm[[d$id]]; a <- cap$glmm[[d$id]]
    for (qq in c("est", "se", "ci_lb", "ci_ub", "pval", "tau2")) add("one_stage_glmm", d$id, qq, "T3", a[[qq]], r[[qq]])
  }
  ch <- do.call(rbind, rows)
  ch$absdiff <- abs(ch$app - ch$ref)
  ch$pass <- within_tol(ch$app, ch$ref, "T1")
  for (t in names(TOL)) { i <- ch$tier == t; ch$pass[i] <- within_tol(ch$app[i], ch$ref[i], t) }
  ch
}

spec_checks <- function(cap, corpus) {
  out <- list()
  for (d in corpus$glmm) { a <- cap$glmm[[d$id]]
    out[[length(out) + 1]] <- data.frame(check = "S1", item = d$id,
      pass = !is.null(a) && !isTRUE(a$reports_treatment_pi) && !isTRUE(a$reports_treatment_I2)) }
  s4 <- cap$spec$S4
  out[[length(out) + 1]] <- data.frame(check = "S4", item = "analysisApproach=one-stage", pass = !is.null(s4) && !isTRUE(s4$identical))
  for (d in corpus$lmm) { a <- cap$lmm[[d$id]]
    out[[length(out) + 1]] <- data.frame(check = "S5", item = d$id, pass = !is.null(a) && !isTRUE(a$reports_Q)) }
  do.call(rbind, out)
}
