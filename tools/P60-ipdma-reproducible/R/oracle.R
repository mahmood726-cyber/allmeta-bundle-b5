# R reference for every corpus item (PREREG section 4) -> refs/oracle.json
# Run from the archive root:  Rscript --no-environ R/oracle.R
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite); library(metafor); library(survival); library(lme4) })
check_versions()
source("R/pql.R")
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
df_of <- function(rows) as.data.frame(lapply(rows, unlist), stringsAsFactors = FALSE)

# ---- two-stage: per-study estimates --------------------------------------------------------------
study_es <- function(d) {
  r <- df_of(d$rows); st <- unique(r$study)
  if (d$outcome == "binary") {
    a <- sapply(st, function(s) sum(r$event[r$study == s & r$treatment == 1]))
    n1 <- sapply(st, function(s) sum(r$study == s & r$treatment == 1))
    c <- sapply(st, function(s) sum(r$event[r$study == s & r$treatment == 0]))
    n0 <- sapply(st, function(s) sum(r$study == s & r$treatment == 0))
    es <- escalc("OR", ai = a, bi = n1 - a, ci = c, di = n0 - c)       # default: add 1/2 to="only0"
    data.frame(study = st, yi = as.numeric(es$yi), vi = as.numeric(es$vi))
  } else if (d$outcome == "continuous") {
    g <- function(s, t, f) f(r$outcome[r$study == s & r$treatment == t])
    es <- escalc("MD", m1i = sapply(st, g, 1, mean), sd1i = sapply(st, g, 1, sd), n1i = sapply(st, g, 1, length),
                 m2i = sapply(st, g, 0, mean), sd2i = sapply(st, g, 0, sd), n2i = sapply(st, g, 0, length))
    data.frame(study = st, yi = as.numeric(es$yi), vi = as.numeric(es$vi))
  } else {
    o <- t(sapply(st, function(s) {
      f <- coxph(Surv(time, event) ~ treatment, data = r[r$study == s, ], ties = "efron",
                 control = coxph.control(eps = 1e-12, iter.max = 100, toler.chol = 1e-14))
      c(coef(f), vcov(f))
    }))
    data.frame(study = st, yi = o[, 1], vi = o[, 2])
  }
}
fit_two <- function(es, method, hksj) {
  m <- if (method == "FE") "EE" else method
  f <- rma(yi, vi, data = es, method = m, test = if (hksj) "adhoc" else "z",
           control = list(threshold = 1e-12, tol = 1e-14, maxiter = 10000))
  k <- nrow(es); se <- as.numeric(f$se); est <- as.numeric(f$b)
  out <- list(est = est, se = se, ci_lb = f$ci.lb, ci_ub = f$ci.ub, pval = f$pval,
              tau2 = f$tau2, I2 = f$I2, H2 = f$H2, Q = f$QE, QEp = f$QEp)
  if (method != "FE") {
    h <- qt(0.975, k - 1) * sqrt(f$tau2 + se^2)
    out$pi_lb <- est - h; out$pi_ub <- est + h
  }
  out
}
ref <- list(studies = list(), two_stage = list(), lmm = list(), glmm = list(), glmm_descriptive = list(), selfchecks = list())
sc <- function(name, ok, detail = "") ref$selfchecks[[length(ref$selfchecks) + 1]] <<- list(check = name, pass = isTRUE(ok), detail = detail)
ES <- list()
for (d in corpus$two_stage) {
  es <- study_es(d); ES[[d$id]] <- es
  ref$studies[[d$id]] <- lapply(seq_len(nrow(es)), function(i) list(study = es$study[i], yi = es$yi[i], vi = es$vi[i]))
  # self-checks (app-independent)
  w <- 1 / es$vi; mu <- sum(w * es$yi) / sum(w); Q <- sum(w * (es$yi - mu)^2); k <- nrow(es)
  dl <- max(0, (Q - (k - 1)) / (sum(w) - sum(w^2) / sum(w)))
  sc(paste("DL closed form", d$id), abs(dl - rma(yi, vi, data = es, method = "DL")$tau2) < 1e-12)
  sc(paste("FE closed form", d$id), abs(mu - as.numeric(rma(yi, vi, data = es, method = "EE")$b)) < 1e-12)
  if (d$outcome == "survival") {
    r <- df_of(d$rows)
    br <- sapply(unique(r$study), function(s) coef(coxph(Surv(time, event) ~ treatment, data = r[r$study == s, ], ties = "breslow",
                 control = coxph.control(eps = 1e-12, iter.max = 100, toler.chol = 1e-14))))
    same <- max(abs(br - es$yi)) < 1e-10
    if (grepl("ties", d$id)) sc(paste("tied times change Efron vs Breslow", d$id), !same, sprintf("max |Efron-Breslow| = %.3g", max(abs(br - es$yi))))
    else sc(paste("no event ties: Efron == Breslow", d$id), same)
  }
  if (grepl("zerocell", d$id)) {
    r <- df_of(d$rows); s2 <- r[r$study == es$study[2], ]
    a2 <- sum(s2$event[s2$treatment == 1]); b2 <- sum(s2$treatment == 1) - a2; c2 <- sum(s2$event[s2$treatment == 0]); d2 <- sum(s2$treatment == 0) - c2
    sc("zero-cell correction only in the zero-cell study",
       abs(es$yi[1] - log(0.5 * 17.5 / (20.5 * 3.5))) < 1e-14 && abs(es$yi[2] - log(a2 * d2 / (b2 * c2))) < 1e-14,
       sprintf("study1 yi=%.6f study2 yi=%.6f", es$yi[1], es$yi[2]))
  }
}
for (cf in corpus$configs) {
  ref$two_stage[[cf$id]] <- fit_two(ES[[cf$dataset]], cf$method, isTRUE(cf$hksj))
}
# T2 justification evidence: metafor at its default threshold vs the tight reference (descriptive)
t2gap <- 0
for (cf in corpus$configs) if (cf$method %in% c("REML", "ML", "PM") && !isTRUE(cf$hksj)) {
  m <- rma(yi, vi, data = ES[[cf$dataset]], method = cf$method)
  t2gap <- max(t2gap, abs(m$tau2 - ref$two_stage[[cf$id]]$tau2) / max(1, ref$two_stage[[cf$id]]$tau2))
}
# A1: descriptive only (not an oracle self-check): how far metafor's default stopping rule, which the page copies, lands from the tight fit
ref$descriptive$metafor_default_threshold_max_rel_tau2_gap <- t2gap

# ---- one-stage continuous: lme4 ML ----------------------------------------------------------------
for (d in corpus$lmm) {
  r <- df_of(d$rows); r$study <- factor(r$study, levels = unique(r$study))
  cv <- unlist(d$covariates)
  fo <- as.formula(paste("outcome ~ treatment", if (length(cv)) paste("+", paste(cv, collapse = " + ")) else "", "+ (1 + treatment | study)"))
  ctl1 <- lmerControl(optimizer = "bobyqa", optCtrl = list(rhoend = 1e-12, maxfun = 1e6), calc.derivs = FALSE,
                      check.conv.singular = "ignore", check.conv.grad = "ignore", check.conv.hess = "ignore")
  ctl2 <- lmerControl(optimizer = "Nelder_Mead", optCtrl = list(FtolAbs = 1e-15, FtolRel = 1e-15, XtolRel = 1e-12, maxfun = 1e6),
                      calc.derivs = FALSE, check.conv.singular = "ignore", check.conv.grad = "ignore", check.conv.hess = "ignore")
  f1 <- lmer(fo, data = r, REML = FALSE, control = ctl1)
  f2 <- lmer(fo, data = r, REML = FALSE, control = ctl2)
  # A2: restart bobyqa from the Nelder-Mead solution; the optimum must be reproduced from a different start
  f3 <- lmer(fo, data = r, REML = FALSE, control = ctl1, start = list(theta = getME(f2, "theta")))
  stable <- abs(deviance(f1) - deviance(f3)) < 1e-8 && max(abs(fixef(f1) - fixef(f3))) < 1e-7
  sc(paste("lme4 optimum reproduced from a second start", d$id), stable, sprintf("ddev=%.3g dfix=%.3g (Nelder-Mead alone: ddev=%.3g dfix=%.3g)",
     abs(deviance(f1) - deviance(f3)), max(abs(fixef(f1) - fixef(f3))), abs(deviance(f1) - deviance(f2)), max(abs(fixef(f1) - fixef(f2)))))
  vc <- as.matrix(VarCorr(f1)$study); K <- nlevels(r$study)
  est <- unname(fixef(f1)["treatment"])
  se <- sqrt(as.matrix(vcov(f1))["treatment", "treatment"])
  z <- qnorm(0.975); h <- qt(0.975, K - 1) * sqrt(se^2 + vc[2, 2])
  ref$lmm[[d$id]] <- list(stable = stable, est = est, se = se, ci_lb = est - z * se, ci_ub = est + z * se,
                          pval = 2 * pnorm(-abs(est / se)), tau1sq = vc[2, 2], tau0sq = vc[1, 1], cov01 = vc[1, 2],
                          sigma2 = sigma(f1)^2, pi_lb = est - h, pi_ub = est + h, singular = isSingular(f1), deviance = deviance(f1))
}

# ---- one-stage binary: reference PQL (+ glmer, descriptive) ---------------------------------------
for (d in corpus$glmm) {
  r <- df_of(d$rows); cv <- unlist(d$covariates)
  X <- cbind(1, r$treatment, as.matrix(r[, cv, drop = FALSE]))
  f <- pql_fit(r$event, X, r$study)
  sc(paste("PQL reference converged and tau2 score ~ 0", d$id), f$converged && (abs(f$score) < 1e-8 || f$at_bound),
     sprintf("iter=%d score=%.3g tau2=%.6g", f$iterations, f$score, f$tau2))
  est <- f$beta[2]; se <- f$se[2]; z <- qnorm(0.975)
  ref$glmm[[d$id]] <- list(est = est, se = se, ci_lb = est - z * se, ci_ub = est + z * se, pval = 2 * pnorm(-abs(est / se)), tau2 = f$tau2)
  r$study <- factor(r$study, levels = unique(r$study))
  fo <- as.formula(paste("event ~ treatment", if (length(cv)) paste("+", paste(cv, collapse = " + ")) else "", "+ (1 | study)"))
  g1 <- glmer(fo, data = r, family = binomial, nAGQ = 1)
  g20 <- glmer(fo, data = r, family = binomial, nAGQ = 20)
  ref$glmm_descriptive[[d$id]] <- list(laplace_est = unname(fixef(g1)["treatment"]), laplace_se = sqrt(vcov(g1)["treatment", "treatment"]),
                                       laplace_tau2 = as.numeric(VarCorr(g1)$study), agq20_est = unname(fixef(g20)["treatment"]),
                                       agq20_se = sqrt(vcov(g20)["treatment", "treatment"]), agq20_tau2 = as.numeric(VarCorr(g20)$study))
}
dir.create("refs", showWarnings = FALSE)
writeLines(toJSON(ref, auto_unbox = TRUE, digits = NA, pretty = FALSE), "refs/oracle.json")
cat(sprintf("oracle: %d study sets, %d two-stage configs, %d LMM, %d GLMM; self-checks %d/%d\n",
  length(ref$studies), length(ref$two_stage), length(ref$lmm), length(ref$glmm),
  sum(sapply(ref$selfchecks, `[[`, "pass")), length(ref$selfchecks)))
