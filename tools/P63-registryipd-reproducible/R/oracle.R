# R reference values (app-independent).  Writes refs/oracle.json.
#  C1: survival::survfit / coxph(ties = "breslow") on the committed registry pseudo-IPD; ridge Breslow specification
#      when an arm has no events or coxph does not converge.
#  C2: QP specification (PAPER.md section 3 + reconstructArmQP documentation), closed form vs quadprog::solve.QP;
#      IPDfromKM::getIPD on the same inputs (Gate 2).
#  AJ: survfit multi-state Aalen-Johansen.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite); library(survival); library(quadprog); library(IPDfromKM) })
t0 <- Sys.time()

# ------------------------------------------------------------------ C1
d <- read.csv("upstream/dist/pseudo_ipd/registry_pseudo_ipd.csv", stringsAsFactors = FALSE)
d$id <- paste0(d$nct, "#", d$comparison)
interp_median <- function(t, S) {          # specification of medianFromKM(..., {interpolate: true})
  pt <- 0; ps <- 1
  for (i in seq_along(t)) {
    if (S[i] <= 0.5 + 1e-12) {
      if (ps > 0.5 && ps - S[i] > 1e-12) return(pt + (ps - 0.5) / (ps - S[i]) * (t[i] - pt))
      return(t[i])
    }
    pt <- t[i]; ps <- S[i]
  }
  NA_real_
}
ridge_breslow <- function(time, status, x, lam = 1) {   # maximise Breslow log partial likelihood - lam*b^2/2
  ev <- sort(unique(time[status == 1])); b <- 0
  for (it in 1:200) {
    U <- -lam * b; I <- lam
    for (et in ev) { r <- time >= et - 1e-12; e <- exp(b * x[r]); S0 <- sum(e); S1 <- sum(x[r] * e)
      dk <- sum(status == 1 & abs(time - et) < 1e-12); sx <- sum(x[status == 1 & abs(time - et) < 1e-12])
      p <- S1 / S0; U <- U + sx - dk * p; I <- I + dk * (p - p * p) }
    st <- U / I; b <- b + st; if (abs(st) < 1e-13) break
  }
  b
}
c1 <- list(); byid <- split(d, d$id)
for (id in unique(d$id)) {
  s <- byid[[id]]; o <- list()
  tau <- min(max(c(0, s$time[s$arm == "exp"])), max(c(0, s$time[s$arm == "ctl"])))   # an empty arm has largest time 0
  for (a in c("exp", "ctl")) {
    z <- s[s$arm == a, ]
    if (!nrow(z)) { o[[a]] <- list(t = numeric(0), S = numeric(0), med = NA_real_, medi = NA_real_, rmst = 0); next }  # PREREG A1
    f <- survfit(Surv(time, status) ~ 1, data = z)
    tb <- summary(f)$table
    # survfit refuses a truncation point before its first time; there S(t) = 1 on [0, tau], so the RMST is tau
    rm <- if (tau < min(f$time)) tau else unname(summary(f, rmean = tau)$table["rmean"])
    o[[a]] <- list(t = f$time, S = f$surv, med = unname(tb["median"]), medi = interp_median(f$time, f$surv), rmst = rm)
  }
  s$x <- as.integer(s$arm == "exp")
  sep <- sum(s$status[s$x == 1]) == 0 || sum(s$status[s$x == 0]) == 0
  wmsg <- character(0)
  fit <- if (sep) NULL else tryCatch(withCallingHandlers(coxph(Surv(time, status) ~ x, data = s, ties = "breslow"),
           warning = function(w) { wmsg <<- c(wmsg, conditionMessage(w)); invokeRestart("muffleWarning") }), error = function(e) NULL)
  conv <- !is.null(fit) && is.finite(coef(fit)) && !any(grepl("converge|infinite", wmsg))
  if (!sep && !is.null(fit) && conv) o$cox <- list(beta = unname(coef(fit)), ref = "coxph_breslow")
  else o$cox <- list(beta = ridge_breslow(s$time, s$status, s$x, 1), ref = if (sep) "ridge1_separated" else "ridge1_nonconverged",
                     coxph_beta = if (is.null(fit)) NULL else unname(coef(fit)))
  o$tau <- tau
  c1[[id]] <- o
}

# ------------------------------------------------------------------ C2
pava_dec <- function(s) {                  # isotonic non-increasing fit, unit weights
  v <- -s; vals <- c(); wts <- c(); starts <- c()
  for (i in seq_along(v)) { cv <- v[i]; cw <- 1; cs <- i
    while (length(vals) && vals[length(vals)] >= cv) { pv <- vals[length(vals)]; pw <- wts[length(wts)]; cs <- starts[length(starts)]
      vals <- vals[-length(vals)]; wts <- wts[-length(wts)]; starts <- starts[-length(starts)]
      cv <- (pv * pw + cv * cw) / (pw + cw); cw <- pw + cw }
    vals <- c(vals, cv); wts <- c(wts, cw); starts <- c(starts, cs) }
  out <- numeric(length(v)); ends <- c(starts[-1] - 1, length(v))
  for (b in seq_along(vals)) out[starts[b]:ends[b]] <- -vals[b]
  out
}
jsround <- function(x) floor(x + 0.5)      # JavaScript Math.round
qp_spec <- function(a) {
  pts <- a$km_points; t <- sapply(pts, function(p) p$t); S <- sapply(pts, function(p) p$S)
  ok <- is.finite(t) & is.finite(S); t <- t[ok]; S <- S[ok]; o <- order(t); t <- t[o]; S <- S[o]
  if (!(length(t) && abs(t[1]) < 1e-9)) { t <- c(0, t); S <- c(1, S) }
  S <- pava_dec(pmin(1, pmax(0, S))); nt <- length(t); N <- if (is.null(a$N)) 1 else a$N
  h <- numeric(nt); for (k in 2:nt) h[k] <- min(0.999, max(0, if (S[k - 1] > 0) 1 - S[k] / S[k - 1] else 0))
  n0 <- numeric(nt + 1); n0[2] <- N; if (nt >= 2) for (k in 2:nt) n0[k + 1] <- n0[k] * (1 - h[k])
  E0 <- sum(h[2:nt] * n0[2:nt])
  A <- numeric(nt)
  for (k in 2:nt) { s <- 0; if (k + 1 <= nt) for (m in (k + 1):nt) { pr <- 1; if (k + 1 <= m - 1) for (l in (k + 1):(m - 1)) pr <- pr * (1 - h[l]); s <- s + h[m] * pr }; A[k] <- -s }
  sumA2 <- sum(A[2:nt]^2); if (sumA2 <= 0) sumA2 <- 1
  E <- a$total_events; Et <- if (!is.null(E) && E > 0) min(E, E0) else E0
  lam <- (Et - E0) / sumA2; cc <- numeric(nt); cc[2:nt] <- pmax(0, lam * A[2:nt])
  # quadprog: min 1/2 |c|^2  s.t.  sum A_k c_k = Et - E0,  c >= 0   (k = 2..nt)
  qp <- NULL
  if (!is.null(E) && E > 0 && E < E0 && any(A[2:nt] != 0)) {
    m <- nt - 1; sol <- solve.QP(Dmat = diag(m), dvec = rep(0, m), Amat = cbind(A[2:nt], diag(m)), bvec = c(Et - E0, rep(0, m)), meq = 1)
    qp <- list(closed = cc[2:nt], solveQP = sol$solution)
  }
  # realisation
  time <- c(); status <- c(); n <- N
  for (k in 2:nt) { dk <- min(jsround(h[k] * n), n); t0 <- t[k - 1]; t1 <- t[k]
    if (dk > 0) { time <- c(time, t0 + (t1 - t0) * ((0:(dk - 1)) + 0.5) / max(1, dk)); status <- c(status, rep(1, dk)) }
    ck <- min(jsround(cc[k]), n - dk); if (ck > 0) { time <- c(time, rep(t1, ck)); status <- c(status, rep(0, ck)) }
    n <- n - dk - max(ck, 0) }
  tailT <- if (is.null(a$follow_up_max)) t[nt] else a$follow_up_max
  rem <- max(0, jsround(n)); if (rem > 0) { time <- c(time, rep(tailT, rem)); status <- c(status, rep(0, rem)) }
  list(time = time, status = status, E0 = E0, Etarget = Et, qp = qp)
}
c2in <- fromJSON("corpus/c2_inputs.json", simplifyVector = FALSE)
ipdfromkm <- function(a) {
  t <- sapply(a$km_points, function(p) p$t); S <- sapply(a$km_points, function(p) p$S)
  nar <- a$nar_points
  te <- if (is.null(a$total_events)) NULL else as.numeric(a$total_events)
  res <- tryCatch({
    setTimeLimit(elapsed = 120, transient = TRUE); on.exit(setTimeLimit(elapsed = Inf), add = TRUE)
    prep <- if (length(nar)) preprocess(dat = data.frame(t, S), trisk = sapply(nar, function(p) p$t), nrisk = sapply(nar, function(p) p$n), maxy = 1)
            else preprocess(dat = data.frame(t, S), trisk = 0, nrisk = a$N, maxy = 1)
    g <- suppressWarnings(getIPD(prep = prep, armID = 1, tot.events = te)); g$IPD
  }, error = function(e) conditionMessage(e))
  if (is.character(res)) return(list(refused = TRUE, error = res))
  f <- survfit(Surv(res$time, res$status) ~ 1)
  list(refused = FALSE, time = as.numeric(res$time), status = as.integer(res$status), events = sum(res$status),
       censored = sum(res$status == 0), median = unname(summary(f)$table["median"]))
}
c2 <- list()
for (a in c2in$arms) {
  q <- qp_spec(a)
  c2[[a$id]] <- list(posted_events = !is.null(a$total_events), qp = q, ipdfromkm = ipdfromkm(a))
}

# ------------------------------------------------------------------ AJ
aj <- list()
for (cf in fromJSON("corpus/aj_inputs.json", simplifyVector = FALSE)$configs) {
  tt <- unlist(cf$time); cs <- unlist(cf$cause)
  f <- survfit(Surv(tt, factor(cs, levels = 0:2)) ~ 1)
  st <- colnames(f$pstate); if (is.null(st)) st <- f$states
  aj[[cf$id]] <- list(t = f$time, cif1 = f$pstate[, which(f$states == "1")], cif2 = f$pstate[, which(f$states == "2")])
}
dir.create("refs", showWarnings = FALSE)
writeLines(toJSON(list(versions = as.list(check_versions()), c1 = c1, c2 = c2, aj = aj), auto_unbox = TRUE, digits = NA,
                  null = "null", na = "null"), "refs/oracle.json")
cat(sprintf("oracle: c1 %d comparisons, c2 %d arms, aj %d configurations in %.1f s; R peak %.0f MB\n", length(c1), length(c2),
    length(aj), as.numeric(difftime(Sys.time(), t0, units = "secs")), sum(gc()[, 6])))
