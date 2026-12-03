# Builds corpus/corpus.json (PREREG section 4). Run from the archive root: Rscript --no-environ R/build_corpus.R
source("R/common.R")
suppressPackageStartupMessages(library(jsonlite))
check_versions()
g17 <- function(x) sprintf("%.17g", x)
mkrows <- function(lab, s, f, se) lapply(seq_along(s), function(i) list(label = lab[i], s = g17(s[i]), f = g17(f[i]), se = g17(se[i])))
totext <- function(rows) paste(vapply(rows, function(r) paste(r$label, r$s, r$f, r$se, sep = ", "), ""), collapse = "\n")
cfgs <- list()
add <- function(id, group, rows, text = totext(rows), meta = list()) {
  cfgs[[length(cfgs) + 1]] <<- list(id = id, group = group, text = text, rows = rows, meta = meta)
}
sim_set <- function(k, R2, sepat, rho) {
  r <- sqrt(R2); sa <- 0.25; sb <- 0.20
  z1 <- rnorm(k); z2 <- rnorm(k)
  alpha <- -0.30 + sa * z1; beta <- -0.15 + sb * (r * z1 + sqrt(1 - r^2) * z2)
  se <- if (sepat == "hom") rep(0.10, k) else exp(runif(k, log(0.03), log(0.30)))
  u1 <- rnorm(k); u2 <- rnorm(k)
  es <- se * u1; ef <- se * (rho * u1 + sqrt(1 - rho^2) * u2)
  list(s = alpha + es, f = beta + ef, se = se)
}

## A. grid
set.seed(52052)
for (R2 in c(0.9, 0.5, 0)) for (k in c(5, 30)) for (sepat in c("hom", "het")) for (rho in c(0, 0.6)) for (rep in 1:4) {
  d <- sim_set(k, R2, sepat, rho)
  id <- sprintf("G_R%02d_k%d_%s_rho%02d_r%d", round(100 * R2), k, sepat, round(10 * rho), rep)
  add(id, "grid", mkrows(sprintf("T%02d", seq_len(k)), d$s, d$f, d$se),
      meta = list(R2_true = R2, k = k, se_pattern = sepat, rho_w = rho, replicate = rep))
}

## B. edge and probe sets
set.seed(52054)
lab <- function(k) sprintf("T%02d", seq_len(k))
add("E01_k2", "edge", mkrows(lab(2), c(-0.4, -0.1), c(-0.3, -0.05), c(0.1, 0.12)))
for (j in 1:3) { d <- sim_set(3, 0.9, "het", 0); add(sprintf("E0%d_k3", j + 1), "edge", mkrows(lab(3), d$s, d$f, d$se)) }
add("E05_zero_var_s", "edge", mkrows(lab(5), rep(-0.2, 5), c(-0.31, -0.12, -0.25, -0.02, -0.40), c(0.08, 0.10, 0.12, 0.09, 0.11)))
add("E06_constant_f", "edge", mkrows(lab(5), c(-0.5, -0.3, -0.1, -0.2, -0.6), rep(-0.2, 5), c(0.08, 0.10, 0.12, 0.09, 0.11)))
add("E07_flat_f_apptest", "edge", mkrows(lab(5), c(-12, -8, -15, -5, -10), c(-0.21, -0.20, -0.22, -0.19, -0.205), rep(0.10, 5)))
add("E08_slope_zero", "edge", mkrows(lab(4), c(-1, -0.5, 0.5, 1), c(0.3, 0.1, 0.1, 0.3), rep(0.1, 4)))
d <- sim_set(10, 0.9, "het", 0); add("E09_large_offset", "edge", mkrows(lab(10), 50 + rnorm(10, 0, 0.05), d$f, d$se))
d <- sim_set(8, 0.9, "hom", 0)
z1 <- rnorm(8); alpha <- -0.3 + 0.25 * z1; beta <- -0.15 + 0.2 * (0.95 * z1 + sqrt(1 - 0.95^2) * rnorm(8))
add("E10_precise", "edge", mkrows(lab(8), alpha + 0.005 * rnorm(8), beta + 0.005 * rnorm(8), rep(0.005, 8)))
s11 <- c(-0.6, -0.4, -0.2, 0, 0.2, 0.4); add("E11_adj_clip", "edge", mkrows(lab(6), s11, 0.5 * s11, rep(0.05, 6)))
add("E12_page_example", "edge", mkrows(paste("Trial", LETTERS[1:6]), c(-9.4, -4.3, -8.7, -7.0, -11.0, -2.3),
    c(-0.21, -0.26, -0.30, -0.18, -0.34, -0.13), c(0.06, 0.11, 0.18, 0.09, 0.14, 0.07)))
add("E13_repo_test_pairs", "edge", mkrows(sprintf("T%d", 0:5), c(-12, -8, -15, -5, -10, -17),
    c(-0.30, -0.15, -0.40, -0.05, -0.22, -0.50), c(0.10, 0.12, 0.09, 0.15, 0.11, 0.08)))
add("E14_tied_s", "edge", mkrows(lab(6), c(-0.4, -0.4, -0.2, -0.2, -0.1, -0.6), c(-0.35, -0.28, -0.12, -0.20, -0.05, -0.47),
    c(0.07, 0.09, 0.11, 0.08, 0.10, 0.12)))
d <- sim_set(200, 0.9, "het", 0.3); add("E15_k200", "edge", mkrows(lab(200), d$s, d$f, d$se))
v <- mkrows(lab(5), c(-0.45, -0.20, -0.33, -0.05, -0.61), c(-0.30, -0.10, -0.26, 0.02, -0.41), c(0.09, 0.11, 0.10, 0.12, 0.08))
txt <- paste(c("# comment line", "", "Bad SE, -0.3, -0.2, 0", "Three fields, -0.3, -0.2", "Nonnumeric, abc, -0.2, 0.1",
               strsplit(totext(v), "\n")[[1]]), collapse = "\n")
add("E16_parse_probe", "edge", v, text = txt)
v <- mkrows(c("A", "B", "C"), c(-0.45, -0.20, -0.33), c(-0.30, -0.10, -0.26), c(0.09, 0.11, 0.10))
add("E17_negative_se_dropped", "edge", v, text = paste(c(strsplit(totext(v), "\n")[[1]][1:2], "Neg, -0.5, -0.4, -0.1",
    strsplit(totext(v), "\n")[[1]][3]), collapse = "\n"))

dir.create("corpus", showWarnings = FALSE)
writeLines(toJSON(cfgs, auto_unbox = TRUE, pretty = TRUE, digits = NA), "corpus/corpus.json")
cat(length(cfgs), "configurations written\n")
