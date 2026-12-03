# One-command gate:  Rscript --no-environ R/validate.R [--no-oracle] [--recapture]   (from the archive root)
# Rebuilds the R reference, scores the captured pages, runs the planted defects, compares the counts
# with expected/paper_values.json and exits non-zero on any discrepancy.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite) })
check_versions()
args <- commandArgs(TRUE)
if (file.exists("COMMIT")) cat("archive copy commit:", readLines("COMMIT", warn = FALSE)[1], "\n")
if (!"--no-oracle" %in% args) { source("R/oracle.R", local = new.env()) }
source("R/compare.R")
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
ref <- fromJSON("refs/oracle.json", simplifyVector = FALSE)
dir.create("results", showWarnings = FALSE)
status <- 0L
self <- do.call(rbind, lapply(ref$selfchecks, as.data.frame))
write.csv(self, "results/oracle-selfchecks.csv", row.names = FALSE)
cat(sprintf("oracle self-checks (page-independent): %d/%d\n", sum(self$pass), nrow(self)))
if (!all(self$pass)) status <- 1L

if ("--recapture" %in% args) {          # re-run the page captures and require byte-identical output
  for (v in c("original", "fixed", "legacy")) {
    if (!file.exists(file.path("captured", paste0(v, ".json")))) next
    tmp <- file.path(tempdir(), paste0(v, ".json"))
    rc <- system2("node", c("harness/run_app.cjs", file.path("app", v, "ipd-meta-pro.html"), "corpus/corpus.json", tmp), stdout = FALSE)
    same <- rc == 0 && identical(readLines(tmp, warn = FALSE), readLines(file.path("captured", paste0(v, ".json")), warn = FALSE))
    cat(sprintf("recapture %-8s: %s\n", v, if (same) "identical" else "DIFFERS")); if (!same) status <- 1L
  }
}

summ <- function(ch) aggregate(cbind(checks = 1, passed = as.integer(pass)) ~ category + quantity + tier, data = ch, FUN = sum)
score <- function(variant) {
  f <- file.path("captured", paste0(variant, ".json"))
  if (!file.exists(f)) return(NULL)
  cap <- fromJSON(f, simplifyVector = FALSE)
  ch <- compare(cap, ref, corpus); sp <- spec_checks(cap, corpus)
  write.csv(ch, file.path("results", paste0("checks-", variant, ".csv")), row.names = FALSE)
  write.csv(summ(ch[ch$bucket == "gated", ]), file.path("results", paste0("summary-", variant, ".csv")), row.names = FALSE)
  write.csv(sp, file.path("results", paste0("spec-", variant, ".csv")), row.names = FALSE)
  g <- ch[ch$bucket == "gated", ]; x <- ch[ch$bucket != "gated", ]
  cat(sprintf("%-9s numeric %d/%d checks passed; spec %d/%d; outside N/N (no stable reference) %d checks; harness errors %d\n",
    variant, sum(g$pass), nrow(g), sum(sp$pass), nrow(sp), nrow(x), length(cap$errors)))
  list(ch = ch, g = g, sp = sp, cap = cap)
}
orig <- score("original"); fixed <- score("fixed"); legacy <- score("legacy")
if (is.null(orig)) { cat("MISSING capture: captured/original.json\n"); status <- 1L }
if (!is.null(fixed) && (!all(fixed$g$pass) || !all(fixed$sp$pass))) status <- 1L

## Planted defects (PREREG 6): each must ADD failures to the corrected (else original) baseline
plants <- list()
base <- if (!is.null(fixed)) fixed else orig
if (!is.null(base)) {
  B <- base$cap; nb <- sum(!base$g$pass)
  cfs <- sapply(corpus$configs, `[[`, "id")
  dl <- cfs[sapply(corpus$configs, function(c) c$method == "DL" && !isTRUE(c$hksj))][1]
  reml <- cfs[sapply(corpus$configs, function(c) c$method == "REML" && !isTRUE(c$hksj) && isTRUE(ref$two_stage[[c$id]]$tau2 > 0))][1]
  lm1 <- names(ref$lmm)[sapply(ref$lmm, function(r) isTRUE(r$stable))][1]
  gl1 <- names(ref$glmm)[1]
  mv <- function(v, r, f) v + f * max(1, abs(r))
  P1 <- B; P1$two_stage[[dl]]$est <- mv(B$two_stage[[dl]]$est, ref$two_stage[[dl]]$est, 1e-8)
  P2 <- B; P2$two_stage[[cfs[1]]] <- NULL
  P3 <- B; P3$two_stage[[reml]]$tau2 <- mv(B$two_stage[[reml]]$tau2, ref$two_stage[[reml]]$tau2, 1e-4)
  P4 <- B; P4$lmm[[lm1]]$est <- mv(B$lmm[[lm1]]$est, ref$lmm[[lm1]]$est, 1e-3)
  P5 <- B; P5$glmm[[gl1]]$tau2 <- mv(B$glmm[[gl1]]$tau2, ref$glmm[[gl1]]$tau2, 1e-3)
  lab <- c(P1 = paste("DL estimate +1e-8 x max(1,|R|):", dl), P2 = paste("configuration dropped:", cfs[1]),
           P3 = paste("REML tau2 +1e-4 x max(1,|R|):", reml), P4 = paste("one-stage continuous estimate +1e-3 x max(1,|R|):", lm1),
           P5 = paste("one-stage binary tau2 +1e-3 x max(1,|R|):", gl1))
  for (nm in names(lab)) {
    ch <- compare(get(nm), ref, corpus); g <- ch[ch$bucket == "gated", ]
    rej <- sum(!g$pass) > nb
    plants[[nm]] <- rej
    cat(sprintf("planted %s (%s): %s (%d failing checks vs %d in baseline)\n", nm, lab[[nm]], if (rej) "REJECTED" else "NOT REJECTED", sum(!g$pass), nb))
    if (!rej) status <- 1L
  }
  cat(sprintf("PLANTED DEFECTS: %d/%d rejected\n", sum(unlist(plants)), length(plants)))
}
cnt <- function(s) if (is.null(s)) NULL else list(numeric = list(passed = sum(s$g$pass), total = nrow(s$g)),
  spec = list(passed = sum(s$sp$pass), total = nrow(s$sp)), outside_no_stable_reference = sum(s$ch$bucket != "gated"))
counts <- list(original = cnt(orig), fixed = cnt(fixed), legacy = cnt(legacy),
               oracle_selfchecks = list(passed = sum(self$pass), total = nrow(self)), planted = plants)
counts <- counts[!sapply(counts, is.null)]
writeLines(toJSON(counts, auto_unbox = TRUE, pretty = TRUE), "results/gate_counts.json")
if (file.exists("expected/paper_values.json")) {
  ex <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)$gate
  same <- identical(toJSON(ex, auto_unbox = TRUE), toJSON(counts, auto_unbox = TRUE))
  cat("expected/paper_values.json gate counts:", if (same) "MATCH" else "MISMATCH", "\n")
  if (!same) status <- 1L
}
cat(if (status == 0) "GATE PASS\n" else "GATE FAIL\n")
quit(status = status)
