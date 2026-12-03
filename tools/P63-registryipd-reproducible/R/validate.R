# One-command gate:  Rscript --no-environ R/validate.R   (run from the archive root)
#   rebuilds the corpus and the R reference and requires the reference identical to refs/oracle.json, scores every
#   page capture (Gate 1), the Guyot-vs-IPDfromKM comparison (Gate 2), the planted defects, the Gate 3 re-run
#   comparison and the PAPER.md trace, and checks every count against expected/paper_values.json.
# Options: --no-oracle (skip the rebuild), --recapture (re-run the page captures in Node.js, require identical output),
#          --rerun (re-run the repository's validation scripts for Gate 3; about 30-60 min).
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite) })
check_versions()
if (file.exists("COMMIT")) cat("archive copy commit:", readLines("COMMIT", warn = FALSE)[1], "\n")
args <- commandArgs(TRUE)
status <- 0L
dir.create("results", showWarnings = FALSE)
if (!"--no-oracle" %in% args) {
  keep <- if (file.exists("refs/oracle.json")) readLines("refs/oracle.json", warn = FALSE) else NULL
  keepc <- lapply(c("corpus/c2_inputs.json", "corpus/aj_inputs.json"), function(f) if (file.exists(f)) readLines(f, warn = FALSE))
  source("R/build_corpus.R", local = new.env())
  same_c <- identical(keepc[[1]], readLines("corpus/c2_inputs.json", warn = FALSE)) && identical(keepc[[2]], readLines("corpus/aj_inputs.json", warn = FALSE))
  cat("corpus rebuild:", if (same_c) "identical" else "DIFFERS", "\n"); if (!same_c) status <- 1L
  source("R/oracle.R", local = new.env())
  same <- !is.null(keep) && identical(keep, readLines("refs/oracle.json", warn = FALSE))
  cat("oracle rebuild:", if (same) "identical" else "DIFFERS", "\n"); if (!same) status <- 1L
}
source("R/compare.R")
ref <- fromJSON("refs/oracle.json", simplifyVector = FALSE)
c2in <- fromJSON("corpus/c2_inputs.json", simplifyVector = FALSE)
self <- oracle_selfchecks(ref)
write.csv(self, "results/oracle-selfchecks.csv", row.names = FALSE)
cat(sprintf("oracle self-checks (app-independent): %d/%d\n", sum(self$pass), nrow(self)))
if (!all(self$pass)) status <- 1L

variants <- c("original-index", "original-dist", "fixed-index", "fixed-dist")
pages <- c("original-index" = "app/original/index.html", "original-dist" = "app/original/dist/registry-ipd.html",
           "fixed-index" = "app/fixed/index.html", "fixed-dist" = "app/fixed/dist/registry-ipd.html")
if ("--recapture" %in% args) for (v in variants) {
  if (!file.exists(pages[[v]])) next
  tmp <- file.path(tempdir(), paste0(v, ".json"))
  rc <- system2("node", c("harness/run_app.cjs", pages[[v]], "corpus", tmp), stdout = FALSE)
  same <- rc == 0 && identical(readLines(tmp, warn = FALSE), readLines(file.path("captured", paste0(v, ".json")), warn = FALSE))
  cat(sprintf("recapture %-15s: %s\n", v, if (same) "identical" else "DIFFERS")); if (!same) status <- 1L
}
summ <- function(ch) aggregate(cbind(checks = 1, passed = pass) ~ category, data = transform(ch, pass = as.integer(pass)), FUN = sum)
g1 <- list(); g2 <- list(); caps <- list()
for (v in variants) {
  f <- file.path("captured", paste0(v, ".json")); if (!file.exists(f)) next
  cap <- fromJSON(f, simplifyVector = FALSE); caps[[v]] <- cap
  ch <- compare_gate1(cap, ref)
  write.csv(ch, file.path("results", paste0("gate1-", v, ".csv")), row.names = FALSE)
  write.csv(summ(ch), file.path("results", paste0("gate1-summary-", v, ".csv")), row.names = FALSE)
  g1[[v]] <- list(passed = sum(ch$pass), total = nrow(ch))
  cat(sprintf("Gate 1 %-15s %d/%d checks\n", v, sum(ch$pass), nrow(ch)))
  x <- compare_gate2(cap, ref)
  write.csv(x, file.path("results", paste0("gate2-", v, ".csv")), row.names = FALSE)
  write.csv(summ(x), file.path("results", paste0("gate2-summary-", v, ".csv")), row.names = FALSE)
  write.csv(gate2_hr(cap, ref, c2in), file.path("results", paste0("gate2-hr-", v, ".csv")), row.names = FALSE)
  g2[[v]] <- list(passed = sum(x$pass), total = nrow(x))
  cat(sprintf("Gate 2 %-15s %d/%d agreement checks (reported, not required)\n", v, sum(x$pass), nrow(x)))
}
target <- if (!is.null(caps[["fixed-index"]])) "fixed-index" else "original-index"
for (v in c("fixed-index", "fixed-dist")) if (!is.null(g1[[v]]) && g1[[v]]$passed != g1[[v]]$total) status <- 1L

## Planted defects: each must add failures to the scored capture
plants <- list()
if (!is.null(caps[[target]])) {
  base <- caps[[target]]; basefail <- sum(!compare_gate1(base, ref)$pass)
  k1 <- names(base$c1)[1]
  kq <- names(base$c2)[sapply(names(base$c2), function(i) isTRUE(ref$c2[[i]]$posted_events) && length(base$c2[[i]]$qp) > 0)][1]
  P1 <- base; P1$c1[[k1]]$exp$S[[2]] <- P1$c1[[k1]]$exp$S[[2]] * (1 + 1e-8)
  # PREREG A2 (post hoc): P1 hit S = 0.0909, so (1 + 1e-8) moved it by 9e-10, below TOL = 1e-9. P1a perturbs the
  # first KM value in [0.5, 1) of the first comparison that has one (so the change is >= 5e-9).
  P1a <- base; hit <- NULL
  for (kk in names(base$c1)) { for (ka in c("exp", "ctl")) { Sv <- unlist(base$c1[[kk]][[ka]]$S); ia <- which(Sv >= 0.5 & Sv < 1)[1]
    if (!is.na(ia)) { hit <- list(kk, ka, ia); break } }; if (!is.null(hit)) break }
  P1a$c1[[hit[[1]]]][[hit[[2]]]]$S[[hit[[3]]]] <- P1a$c1[[hit[[1]]]][[hit[[2]]]]$S[[hit[[3]]]] * (1 + 1e-8)
  P2 <- base; P2$c1[[k1]] <- NULL
  P3 <- base; P3$c1[[k1]]$cox$beta <- P3$c1[[k1]]$cox$beta + 1e-6
  P4 <- base; i4 <- which(sapply(P4$c2[[kq]]$qp, function(r) r[[2]] == 1))[1]; P4$c2[[kq]]$qp[[i4]][[1]] <- P4$c2[[kq]]$qp[[i4]][[1]] + 1e-6
  lab <- c(P1 = "one KM S x (1+1e-8) [pre-registered]", P1a = "first KM S in [0.5, 1) x (1+1e-8) [A2, post hoc]",
           P2 = "one comparison dropped", P3 = "one Cox log-HR +1e-6", P4 = "one QP event time +1e-6")
  for (nm in names(lab)) {
    nf <- sum(!compare_gate1(get(nm), ref)$pass); rej <- nf > basefail
    plants[[nm]] <- rej
    cat(sprintf("planted %s (%s): %s (%d failing checks vs %d)\n", nm, lab[[nm]], if (rej) "REJECTED" else "NOT REJECTED", nf, basefail))
  }
  pre <- c("P1", "P2", "P3", "P4"); am <- c("P1a", "P2", "P3", "P4")
  cat(sprintf("PLANTED DEFECTS on %s: pre-registered set %d/4 rejected; amended set (A2) %d/4 rejected\n", target,
      sum(unlist(plants[pre])), sum(unlist(plants[am]))))
  if (!all(unlist(plants[am]))) status <- 1L      # the gate requires the amended set (PREREG A2)
}

## Gate 3: re-run of the repository's validation scripts + PAPER.md trace
if ("--rerun" %in% args) {
  rc <- system2("node", c("harness/rerun.cjs", "upstream", "work/gold", "results/rerun"))
  if (rc != 0) status <- 1L
}
g3 <- NULL
if (dir.exists("results/rerun")) {
  rc <- system2("node", c("harness/rerun_compare.cjs", "upstream", "results/rerun", "results/gate3-rerun.csv"))
  if (rc != 0) status <- 1L
  g3 <- fromJSON("results/gate3-rerun_summary.json", simplifyVector = FALSE)
}
## Gate 3 committed export: manifest reconstructed_HR (3 dp) vs the R Cox HR on the committed pseudo-IPD rows
man <- fromJSON("upstream/realipd/pseudo_ipd_manifest.json", simplifyVector = FALSE)$comparisons
mrow <- lapply(man, function(m) { id <- paste0(m$nct, "#", m$comparison); r <- ref$c1[[id]]
  hrR <- if (is.null(r)) NA_real_ else round(exp(nul(r$cox$beta)), 3)
  data.frame(id = id, manifest_HR = nul(m$reconstructed_HR), R_HR_3dp = hrR, ref = if (is.null(r)) NA else r$cox$ref,
             n_exp = nul(m$n_exp), n_ctl = nul(m$n_ctl), pass = isTRUE(abs(nul(m$reconstructed_HR) - hrR) < 5e-4 + 1e-12)) })
mrow <- do.call(rbind, mrow)
write.csv(mrow, "results/gate3-manifest-hr.csv", row.names = FALSE)
g3m <- list(passed = sum(mrow$pass), total = nrow(mrow), empty_arm_comparisons = sum(mrow$n_exp == 0 | mrow$n_ctl == 0))
cat(sprintf("Gate 3 committed manifest HR vs R Cox on the committed rows: %d/%d (%d comparisons with an empty arm)\n",
    g3m$passed, g3m$total, g3m$empty_arm_comparisons))
tr <- NULL
if (file.exists("trace/trace.cjs")) {
  rc <- system2("node", c("trace/trace.cjs", ".", "results/trace.csv"))
  if (rc != 0) status <- 1L
  t <- read.csv("results/trace.csv", stringsAsFactors = FALSE)
  tr <- as.list(table(factor(t$class, levels = c("R", "C", "W", "U"))))
  cat(sprintf("PAPER.md trace: %d claims; R %d, C %d, W %d, U %d\n", nrow(t), tr$R, tr$C, tr$W, tr$U))
}
counts <- list(gate1 = g1, oracle_selfchecks = list(passed = sum(self$pass), total = nrow(self)), gate2 = g2,
               planted = plants, gate3_rerun = g3, gate3_manifest = g3m, trace = tr)
writeLines(toJSON(counts, auto_unbox = TRUE, pretty = TRUE, null = "null"), "results/gate_counts.json")
if (file.exists("expected/paper_values.json")) {
  ex <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)$gate
  same <- identical(toJSON(ex, auto_unbox = TRUE, null = "null"), toJSON(counts, auto_unbox = TRUE, null = "null"))
  cat("expected/paper_values.json gate counts:", if (same) "MATCH" else "MISMATCH", "\n")
  if (!same) status <- 1L
}
cat(if (status == 0) "GATE PASS\n" else "GATE FAIL\n")
quit(status = status)
