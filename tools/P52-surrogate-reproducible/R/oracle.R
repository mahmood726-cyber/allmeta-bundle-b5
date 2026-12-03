# R reference values (PREREG section 2) -> refs/oracle.json. Sourced by validate.R or run alone from the archive root.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite); library(metafor); library(Surrogate) })
check_versions()

## Q9 specification parse of the page input (independent of the page code)
spec_parse <- function(text) {
  rows <- list()
  for (ln in strsplit(text, "\r?\n")[[1]]) {
    ln <- trimws(ln); if (!nzchar(ln) || substr(ln, 1, 1) == "#") next
    c <- trimws(strsplit(ln, ",", fixed = TRUE)[[1]]); if (length(c) < 4) next
    v <- suppressWarnings(as.numeric(c[2:4]))
    if (any(!is.finite(v)) || v[3] <= 0) next
    rows[[length(rows) + 1]] <- list(label = c[1], s = v[1], f = v[2], se = v[3])
  }
  rows
}
na2 <- function(x) if (is.null(x) || length(x) == 0 || !is.finite(x)) NA_real_ else as.numeric(x)
A1 <- TRUE                              # PREREG A1 (post hoc); FALSE reproduces the pre-registered oracle
r2_tlma <- function(s, f, w) {          # Surrogate::TrialLevelMA weighted R^2 (Q2, Q8)
  if (length(s) < 2 || var(s) <= 0) return(NA_real_)
  if (A1 && all(f == f[1])) return(NA_real_)   # A1: constant f, R^2 = 0/0 (PREREG section 2)
  na2(suppressWarnings(TrialLevelMA(Alpha.Vector = s, Beta.Vector = f, N.Vector = w, Weighted = TRUE))$Trial.R2[1, 1])
}

one <- function(cfg) {
  rows <- spec_parse(cfg$text); k <- length(rows)
  out <- list(k = k, ok = k >= 3)
  if (k < 3) return(out)
  s <- sapply(rows, `[[`, "s"); f <- sapply(rows, `[[`, "f"); se <- sapply(rows, `[[`, "se"); w <- 1 / se^2
  out$labels <- sapply(rows, `[[`, "label")
  ## Q1 metafor FE meta-regression
  m1 <- if (var(s) > 0) suppressWarnings(rma(yi = f, sei = se, mods = ~ s, method = "FE")) else NULL
  b <- if (!is.null(m1) && length(coef(m1)) == 2) unname(coef(m1)) else c(NA_real_, NA_real_)
  out$intercept <- b[1]; out$slope <- b[2]
  ## Q2 Surrogate::TrialLevelMA
  out$r2_naive <- r2_tlma(s, f, w)
  ## Q3
  out$pearson <- na2(suppressWarnings(cor(s, f)))
  ## Q4 metafor FE intercept-only
  m0 <- suppressWarnings(rma(yi = f, sei = se, method = "FE"))
  out$Q <- m0$QE; out$df <- k - 1
  out$i2 <- if (out$Q > 0) max(0, (out$Q - out$df) / out$Q) else 0
  ## Q5, Q6 specification
  vfo <- var(f); vfa <- vfo - mean(se^2)
  out$adj_degenerate <- (out$Q <= out$df) || (vfa <= 0.25 * vfo) || (var(s) <= 0)
  out$r2_adj <- if (out$adj_degenerate) NA_real_ else min(cov(s, f)^2 / (var(s) * vfa), 1)
  ## Q7
  out$ste <- if (is.finite(out$slope) && abs(out$slope) > 1e-12) -out$intercept / out$slope else NA_real_
  ## Q8
  out$loo <- sapply(seq_len(k), function(j) r2_tlma(s[-j], f[-j], w[-j]))
  fl <- out$loo[is.finite(out$loo)]
  out$loo_min <- if (length(fl)) min(fl) else NA_real_; out$loo_max <- if (length(fl)) max(fl) else NA_real_
  ## self-checks (package vs closed form), app-independent
  sc <- list()
  if (var(s) > 0) {
    l <- lm(f ~ s, weights = w)
    sc$slope_lm <- c(unname(coef(l)[2]), out$slope)
    sc$intercept_lm <- c(unname(coef(l)[1]), out$intercept)
    if (out$Q > 0) sc$r2_metafor_QE <- c(1 - m1$QE / m0$QE, out$r2_naive)
  }
  fbar <- sum(w * f) / sum(w); sc$Q_closed <- c(sum(w * (f - fbar)^2), out$Q)
  if (out$Q > 0) sc$I2_metafor <- c(m0$I2 / 100, out$i2)
  out$selfchecks <- sc
  out
}

build_ref <- function(corpus_file, out_file) {
  corpus <- fromJSON(corpus_file, simplifyVector = FALSE)
  ref <- setNames(lapply(corpus, one), sapply(corpus, `[[`, "id"))
  dir.create(dirname(out_file), showWarnings = FALSE)
  writeLines(toJSON(ref, auto_unbox = TRUE, pretty = TRUE, digits = NA, na = "null"), out_file)
  cat("oracle:", length(ref), "configurations ->", out_file, "\n")
}
A1 <- FALSE; build_ref("corpus/corpus.json", "refs/oracle_prereg.json")
A1 <- TRUE;  build_ref("corpus/corpus.json", "refs/oracle.json")
if (file.exists("corpus/worked_example.json")) build_ref("corpus/worked_example.json", "refs/oracle_worked_example.json")
