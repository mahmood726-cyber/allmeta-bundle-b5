# Builds the simulated IPD corpus (PREREG section 2).  Rscript --no-environ R/build_corpus.R
# Deterministic: every dataset has its own seed, derived from a fixed base seed and its position.
source("R/common.R")
suppressPackageStartupMessages(library(jsonlite))
check_versions()
RNGkind("Mersenne-Twister", "Inversion", "Rejection")
BASE <- 20261103L
lab <- function(i) sprintf("S%02d", i)

sim_binary <- function(k, tau2, seed, zero_study = FALSE) {
  set.seed(seed)
  out <- list()
  for (i in seq_len(k)) {
    n1 <- sample(40:150, 1); n0 <- sample(40:150, 1)
    a <- rnorm(1, qlogis(0.25), 0.5); th <- rnorm(1, -0.4, sqrt(tau2))
    e1 <- rbinom(n1, 1, plogis(a + th)); e0 <- rbinom(n0, 1, plogis(a))
    if (zero_study && i == 1) { n1 <- 20; n0 <- 20; e1 <- rep(0L, 20); e0 <- c(rep(1L, 3), rep(0L, 17)) }
    out[[i]] <- data.frame(study = lab(i), treatment = c(rep(1L, n1), rep(0L, n0)), event = c(e1, e0))
  }
  do.call(rbind, out)
}
sim_continuous <- function(k, tau2, seed, ratio = 1) {
  set.seed(seed)
  out <- list()
  for (i in seq_len(k)) {
    n0 <- sample(30:120, 1); n1 <- if (ratio == 1) sample(30:120, 1) else round(ratio * n0)
    mu <- rnorm(1, 10, 2); th <- rnorm(1, -1, sqrt(tau2)); sdv <- runif(1, 2, 4)
    y1 <- round(rnorm(n1, mu + th, sdv * runif(1, 0.9, 1.1)), 4); y0 <- round(rnorm(n0, mu, sdv), 4)
    out[[i]] <- data.frame(study = lab(i), treatment = c(rep(1L, n1), rep(0L, n0)), outcome = c(y1, y0))
  }
  do.call(rbind, out)
}
sim_survival <- function(k, tau2, seed, ties = FALSE) {
  set.seed(seed)
  out <- list()
  for (i in seq_len(k)) {
    n1 <- sample(40:150, 1); n0 <- sample(40:150, 1)
    lam <- runif(1, 0.03, 0.12); th <- rnorm(1, -0.3, sqrt(tau2))
    t1 <- rexp(n1, lam * exp(th)); t0 <- rexp(n0, lam)
    cens <- pmin(runif(n1 + n0, 6, 48), 24)
    tt <- c(t1, t0); ev <- as.integer(tt <= cens); tt <- pmin(tt, cens)
    tt <- if (ties) ceiling(tt) else round(tt, 6)
    out[[i]] <- data.frame(study = lab(i), treatment = c(rep(1L, n1), rep(0L, n0)), time = tt, event = ev)
  }
  do.call(rbind, out)
}
sim_lmm <- function(K, tau1sq, seed, cov) {
  set.seed(seed)
  out <- list()
  for (i in seq_len(K)) {
    n <- sample(60:200, 1); trt <- rbinom(n, 1, 0.5)
    b0 <- rnorm(1, 0, 2); b1 <- rnorm(1, 0, sqrt(tau1sq)); age <- round(rnorm(n, 0, 1), 3)
    y <- 20 + b0 + (-1.5 + b1) * trt + (if (cov) 0.8 * age else 0) + rnorm(n, 0, 3)
    d <- data.frame(study = lab(i), treatment = trt, outcome = round(y, 4))
    if (cov) d$age <- age
    out[[i]] <- d
  }
  do.call(rbind, out)
}
sim_glmm <- function(K, sdint, seed, cov) {
  set.seed(seed)
  out <- list()
  for (i in seq_len(K)) {
    n <- sample(80:250, 1); trt <- rbinom(n, 1, 0.5); age <- round(rnorm(n, 0, 1), 3)
    a <- rnorm(1, qlogis(0.3), sdint)
    ev <- rbinom(n, 1, plogis(a - 0.5 * trt + (if (cov) 0.4 * age else 0)))
    d <- data.frame(study = lab(i), treatment = trt, event = ev)
    if (cov) d$age <- age
    out[[i]] <- d
  }
  do.call(rbind, out)
}
cols <- function(d) lapply(d, function(v) if (is.factor(v)) as.character(v) else v)

two <- list(); s <- 0L
het <- list(binary = c(none = 0, het = 0.1), continuous = c(none = 0, het = 0.25), survival = c(none = 0, het = 0.05))
for (oc in c("binary", "continuous", "survival")) for (k in c(2, 3, 5, 10)) for (h in names(het[[oc]])) {
  s <- s + 1L; id <- sprintf("TS-%s-k%02d-%s", oc, k, h)
  d <- switch(oc, binary = sim_binary(k, het[[oc]][[h]], BASE + s),
              continuous = sim_continuous(k, het[[oc]][[h]], BASE + s),
              survival = sim_survival(k, het[[oc]][[h]], BASE + s))
  two[[id]] <- list(id = id, outcome = oc, k = k, het = h, seed = BASE + s, rows = cols(d))
}
s <- s + 1L; two[["TS-binary-k05-zerocell"]] <- list(id = "TS-binary-k05-zerocell", outcome = "binary", k = 5, het = "none", seed = BASE + s, rows = cols(sim_binary(5, 0, BASE + s, zero_study = TRUE)))
s <- s + 1L; two[["TS-survival-k05-ties"]] <- list(id = "TS-survival-k05-ties", outcome = "survival", k = 5, het = "none", seed = BASE + s, rows = cols(sim_survival(5, 0, BASE + s, ties = TRUE)))
s <- s + 1L; two[["TS-continuous-k05-unequal"]] <- list(id = "TS-continuous-k05-unequal", outcome = "continuous", k = 5, het = "het", seed = BASE + s, rows = cols(sim_continuous(5, 0.25, BASE + s, ratio = 3)))

METHODS <- c("FE", "DL", "REML", "PM", "ML", "SJ", "HE")
configs <- list()
for (id in names(two)) for (m in METHODS) for (hk in c(FALSE, TRUE)) {
  if (m == "FE" && hk) next   # no R reference for a Hartung-Knapp adjustment of a common-effect model (PREREG 3.1)
  configs[[length(configs) + 1]] <- list(id = sprintf("%s|%s|%s", id, m, if (hk) "HKSJ" else "z"), dataset = id, method = m, hksj = hk)
}

lmm <- list()
for (K in c(5, 10)) for (h in c("none", "het")) for (cv in c(FALSE, TRUE)) {
  s <- s + 1L; id <- sprintf("OS-lmm-K%02d-%s-%s", K, h, if (cv) "age" else "nocov")
  lmm[[id]] <- list(id = id, K = K, het = h, covariates = if (cv) list("age") else list(), seed = BASE + s,
                    rows = cols(sim_lmm(K, if (h == "het") 0.5 else 0, BASE + s, cv)))
}
glmm <- list()
for (K in c(5, 10)) for (h in c("low", "high")) for (cv in c(FALSE, TRUE)) {
  s <- s + 1L; id <- sprintf("OS-glmm-K%02d-%s-%s", K, h, if (cv) "age" else "nocov")
  glmm[[id]] <- list(id = id, K = K, het = h, covariates = if (cv) list("age") else list(), seed = BASE + s,
                     rows = cols(sim_glmm(K, if (h == "high") 0.8 else 0.3, BASE + s, cv)))
}
corpus <- list(base_seed = BASE, two_stage = unname(two), configs = configs, lmm = unname(lmm), glmm = unname(glmm))
dir.create("corpus", showWarnings = FALSE)
writeLines(toJSON(corpus, auto_unbox = TRUE, digits = NA), "corpus/corpus.json")
# sanity: in the no-ties survival datasets no event time is shared with any other time in its study
# (administrative censoring at 24 months gives tied censoring times only, which do not affect the partial likelihood)
for (d in two) if (d$outcome == "survival" && !grepl("ties", d$id)) {
  r <- as.data.frame(d$rows)
  for (st in unique(r$study)) { x <- r[r$study == st, ]; et <- x$time[x$event == 1]; stopifnot(!any(et %in% x$time[duplicated(x$time)]), !any(duplicated(et))) }
}
cat(sprintf("corpus: %d two-stage datasets, %d two-stage configurations, %d one-stage LMM, %d one-stage GLMM datasets, %d patient rows\n",
  length(two), length(configs), length(lmm), length(glmm),
  sum(sapply(c(two, lmm, glmm), function(d) length(d$rows$study)))))
