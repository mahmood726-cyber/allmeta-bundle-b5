# Score one page capture against refs/oracle.json.  Returns a data.frame of checks (Gate 1) and, separately,
# Gate 2 rows (Guyot vs IPDfromKM) and oracle self-checks.
nul <- function(x) if (is.null(x)) NA_real_ else as.numeric(unlist(x))
row <- function(cat, id, ok, detail = "") data.frame(category = cat, id = id, pass = isTRUE(ok), detail = detail, stringsAsFactors = FALSE)

compare_gate1 <- function(cap, ref) {
  out <- list()
  for (id in names(ref$c1)) {
    r <- ref$c1[[id]]; a <- cap$c1[[id]]
    if (is.null(a)) { for (q in c("G1a_km", "G1b_median", "G1c_median_interp", "G1d_rmst")) for (w in c("exp", "ctl"))
        out[[length(out) + 1]] <- row(q, paste0(id, ":", w), FALSE, "missing from capture")
      out[[length(out) + 1]] <- row("G1e_cox", id, FALSE, "missing from capture"); next }
    for (w in c("exp", "ctl")) {
      ra <- r[[w]]; aa <- a[[w]]
      ok <- near(nul(aa$t), nul(ra$t)) && near(nul(aa$S), nul(ra$S))
      out[[length(out) + 1]] <- row("G1a_km", paste0(id, ":", w), ok, if (!ok) sprintf("n %d vs %d; max|dS| %.3g", length(nul(aa$S)), length(nul(ra$S)),
        if (length(nul(aa$S)) == length(nul(ra$S))) max(abs(nul(aa$S) - nul(ra$S))) else NA) else "")
      ok <- near(nul(aa$med), nul(ra$med))
      out[[length(out) + 1]] <- row("G1b_median", paste0(id, ":", w), ok, if (!ok) sprintf("app %s R %s", format(nul(aa$med), digits = 15), format(nul(ra$med), digits = 15)) else "")
      ok <- near(nul(aa$medi), nul(ra$medi))
      out[[length(out) + 1]] <- row("G1c_median_interp", paste0(id, ":", w), ok, if (!ok) sprintf("app %s R %s", format(nul(aa$medi), digits = 15), format(nul(ra$medi), digits = 15)) else "")
      ok <- near(nul(aa$rmst), nul(ra$rmst))
      out[[length(out) + 1]] <- row("G1d_rmst", paste0(id, ":", w), ok, if (!ok) sprintf("app %.15g R %.15g", nul(aa$rmst), nul(ra$rmst)) else "")
    }
    ok <- is.finite(nul(a$cox$beta)) && abs(nul(a$cox$beta) - nul(r$cox$beta)) <= TOL_COX
    out[[length(out) + 1]] <- row("G1e_cox", id, ok, sprintf("%s; app beta %.12g (penalized %s) R %.12g", r$cox$ref, nul(a$cox$beta), isTRUE(a$cox$penalized), nul(r$cox$beta)))
  }
  for (id in names(ref$c2)) {
    r <- ref$c2[[id]]; if (!isTRUE(r$posted_events)) next
    a <- cap$c2[[id]]
    if (is.null(a) || is.null(a$qp)) { out[[length(out) + 1]] <- row("G1f_qp", id, FALSE, "missing from capture"); next }
    m <- matrix(nul(a$qp), ncol = 2, byrow = TRUE)
    ra <- cbind(nul(r$qp$time), nul(r$qp$status))
    oa <- order(m[, 2], m[, 1]); orr <- order(ra[, 2], ra[, 1])
    ok <- nrow(m) == nrow(ra) && all(m[oa, 2] == ra[orr, 2]) && near(m[oa, 1], ra[orr, 1])
    out[[length(out) + 1]] <- row("G1f_qp", id, ok, sprintf("rows %d vs %d; events %d vs %d", nrow(m), nrow(ra), sum(m[, 2]), sum(ra[, 2])))
  }
  for (id in names(ref$aj)) {
    r <- ref$aj[[id]]; a <- cap$aj[[id]]
    ok <- !is.null(a) && near(nul(a$t), nul(r$t)) && near(nul(a$cif1), nul(r$cif1)) && near(nul(a$cif2), nul(r$cif2))
    out[[length(out) + 1]] <- row("G1g_aj", id, ok)
  }
  do.call(rbind, out)
}

oracle_selfchecks <- function(ref) {
  out <- list()
  for (id in names(ref$c2)) { q <- ref$c2[[id]]$qp$qp; if (is.null(q)) next
    a <- nul(q$closed); b <- nul(q$solveQP)
    out[[length(out) + 1]] <- row("S1_qp_closed_vs_solveQP", id, near(a, b, TOL_QP), sprintf("max|d| %.3g", max(abs(a - b)))) }
  do.call(rbind, out)
}

compare_gate2 <- function(cap, ref) {
  suppressPackageStartupMessages(library(survival))
  out <- list()
  for (id in names(ref$c2)) {
    ik <- ref$c2[[id]]$ipdfromkm; a <- cap$c2[[id]]
    if (isTRUE(ik$refused) || is.null(a$guyot)) {
      for (q in c("X1_events", "X2_censored", "X3_median")) out[[length(out) + 1]] <- row(q, id, FALSE,
        if (isTRUE(ik$refused)) paste("IPDfromKM refused:", ik$error) else "engine produced no Guyot reconstruction")
      next }
    m <- matrix(nul(a$guyot), ncol = 2, byrow = TRUE)
    f <- survfit(Surv(m[, 1], m[, 2]) ~ 1); med <- unname(summary(f)$table["median"])
    out[[length(out) + 1]] <- row("X1_events", id, sum(m[, 2]) == nul(ik$events), sprintf("app %d IPDfromKM %d", sum(m[, 2]), nul(ik$events)))
    out[[length(out) + 1]] <- row("X2_censored", id, sum(m[, 2] == 0) == nul(ik$censored), sprintf("app %d IPDfromKM %d", sum(m[, 2] == 0), nul(ik$censored)))
    out[[length(out) + 1]] <- row("X3_median", id, near(med, nul(ik$median)), sprintf("app %s IPDfromKM %s", format(med, digits = 10), format(nul(ik$median), digits = 10)))
  }
  do.call(rbind, out)
}

gate2_hr <- function(cap, ref, c2in) {          # descriptive: two-arm Cox HR from each implementation
  suppressPackageStartupMessages(library(survival))
  hr <- function(e, c) { if (is.null(e) || is.null(c)) return(NA_real_)
    d <- data.frame(time = c(e[, 1], c[, 1]), status = c(e[, 2], c[, 2]), x = c(rep(1, nrow(e)), rep(0, nrow(c))))
    tryCatch(unname(exp(coef(suppressWarnings(coxph(Surv(time, status) ~ x, data = d, ties = "breslow"))))), error = function(z) NA_real_) }
  rows <- list()
  for (t in c2in$trials) {
    ap <- function(i) { g <- cap$c2[[i]]$guyot; if (is.null(g)) NULL else matrix(nul(g), ncol = 2, byrow = TRUE) }
    ik <- function(i) { x <- ref$c2[[i]]$ipdfromkm; if (isTRUE(x$refused)) NULL else cbind(nul(x$time), nul(x$status)) }
    h1 <- hr(ap(t$exp), ap(t$ctl)); h2 <- hr(ik(t$exp), ik(t$ctl))
    rows[[length(rows) + 1]] <- data.frame(trial = t$id, hr_engine_guyot = h1, hr_ipdfromkm = h2, ratio = h1 / h2)
  }
  do.call(rbind, rows)
}
