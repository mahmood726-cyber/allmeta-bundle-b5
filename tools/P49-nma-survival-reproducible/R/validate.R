# One-command gate:  Rscript --no-environ R/validate.R   (run from the archive root)
#   --no-oracle   score against the committed refs/oracle.json instead of rebuilding it (rebuild: several minutes)
#   --recapture   also re-run both page captures in Node.js and require byte-identical output
# Rebuilds the corpus (must be byte-identical), rebuilds the R reference, scores the captured original and corrected
# pages, runs the planted defects, compares the counts with expected/paper_values.json; exit status 0 = GATE PASS.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite) })
check_versions()
args <- commandArgs(TRUE)
status <- 0L
rscript <- file.path(R.home("bin"), "Rscript")
tmpc <- tempfile(fileext = ".json"); tmps1 <- tempfile(fileext = ".csv")
rc <- system2(rscript, c("--no-environ", "R/build_corpus.R", tmpc, tmps1), stdout = FALSE, stderr = FALSE)
same <- rc == 0 && identical(readBin(tmpc, "raw", 1e8), readBin("corpus/corpus.json", "raw", 1e8))
s1 <- if (file.exists(tmps1)) read.csv(tmps1) else data.frame(pass = FALSE)
cat(sprintf("corpus rebuild: %s; S1 survSplit vs pyears %d/%d\n", if (same) "identical" else "DIFFERS", sum(s1$pass), nrow(s1)))
if (!same || !all(s1$pass)) status <- 1L
if (!"--no-oracle" %in% args) {
  rc <- system2(rscript, c("--no-environ", "R/oracle.R"), stdout = FALSE, stderr = FALSE)
  if (rc != 0) { cat("oracle.R FAILED\n"); status <- 1L }
}
self <- read.csv("results/oracle-selfchecks.csv")
cat(sprintf("oracle self-checks S2/S3 (app-independent): %d/%d\n", sum(self$pass), nrow(self)))
if (!all(self$pass)) status <- 1L
if ("--recapture" %in% args) {
  for (v in c("original", "fixed")) {
    tmp <- tempfile(fileext = ".json")
    rc <- system2("node", c("harness/run_app.cjs", file.path("app", v), "corpus/corpus.json", tmp), stdout = FALSE)
    ok <- rc == 0 && identical(readBin(tmp, "raw", 1e8), readBin(file.path("captured", paste0(v, ".json")), "raw", 1e8))
    cat(sprintf("recapture %-8s: %s\n", v, if (ok) "identical" else "DIFFERS")); if (!ok) status <- 1L
  }
}
source("R/compare.R")
ref <- fromJSON("refs/oracle.json", simplifyVector = FALSE)
dir.create("results", showWarnings = FALSE)
summ <- function(ch) aggregate(cbind(checks = 1, passed = pass) ~ category, data = transform(ch, pass = as.integer(pass)), FUN = sum)
score <- function(variant) {
  f <- file.path("captured", paste0(variant, ".json"))
  if (!file.exists(f)) { cat("MISSING capture:", f, "\n"); status <<- 1L; return(NULL) }
  ch <- compare(fromJSON(f, simplifyVector = FALSE), ref)
  write.csv(ch, file.path("results", paste0("checks-", variant, ".csv")), row.names = FALSE)
  write.csv(summ(ch), file.path("results", paste0("summary-", variant, ".csv")), row.names = FALSE)
  cat(sprintf("%-9s %d/%d checks passed (%d ties listed)\n", variant, sum(ch$pass), nrow(ch), sum(ch$tie)))
  ch
}
orig <- score("original"); fixed <- score("fixed")
if (is.null(fixed) || !all(fixed$pass)) status <- 1L

## Planted defects: each must add failing checks to the corrected capture
plants <- list()
if (!is.null(fixed)) {
  base <- fromJSON("captured/fixed.json", simplifyVector = FALSE)
  # P1 target: first fitted interval effect with |logHR| >= 0.2 (so that x (1+1e-8) exceeds 1e-9 relative to max(1,|R|))
  tgt <- NULL
  for (k in names(base$configs)) { iv <- base$configs[[k]]$engine$result$intervals
    for (i in names(iv)) for (t in names(iv[[i]]$effects)) if (is.null(tgt) && abs(iv[[i]]$effects[[t]]$logHR) >= 0.2) tgt <- c(k, i, t) }
  P1 <- base; P1$configs[[tgt[1]]]$engine$result$intervals[[tgt[2]]]$effects[[tgt[3]]]$logHR <-
    P1$configs[[tgt[1]]]$engine$result$intervals[[tgt[2]]]$effects[[tgt[3]]]$logHR * (1 + 1e-8)
  P2 <- base; P2$configs[["C05|re|0.5"]] <- NULL
  P3 <- base; b3 <- P3$configs[["C04|fe|0.5"]]$rendered$blocks[[1]]$rows[[1]][[3]]
  last <- as.integer(substring(b3, nchar(b3))); P3$configs[["C04|fe|0.5"]]$rendered$blocks[[1]]$rows[[1]][[3]] <-
    paste0(substring(b3, 1, nchar(b3) - 1), (last + 1) %% 10)
  desc <- c(P1 = paste("logHR x (1+1e-8) at", paste(tgt, collapse = " / ")), P2 = "configuration C05|re|0.5 dropped",
            P3 = "C04|fe|0.5 interval 1 first row SE string, last digit changed")
  for (nm in c("P1", "P2", "P3")) {
    ch <- compare(get(nm), ref); rej <- sum(!ch$pass) > sum(!fixed$pass)
    plants[[nm]] <- rej
    cat(sprintf("planted %s (%s): %s (%d failing checks)\n", nm, desc[[nm]], if (rej) "REJECTED" else "NOT REJECTED", sum(!ch$pass)))
    if (!rej) status <- 1L
  }
  cat(sprintf("PLANTED DEFECTS: %d/%d rejected\n", sum(unlist(plants)), length(plants)))
}
counts <- list(original = if (!is.null(orig)) list(passed = sum(orig$pass), total = nrow(orig)),
               fixed = if (!is.null(fixed)) list(passed = sum(fixed$pass), total = nrow(fixed)),
               oracle_selfchecks = list(S1 = list(passed = sum(s1$pass), total = nrow(s1)),
                                        S2S3 = list(passed = sum(self$pass), total = nrow(self))),
               planted = plants)
writeLines(toJSON(counts, auto_unbox = TRUE, pretty = TRUE), "results/gate_counts.json")
if (file.exists("expected/paper_values.json")) {
  ex <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)$gate
  same <- identical(toJSON(ex, auto_unbox = TRUE), toJSON(counts, auto_unbox = TRUE))
  cat("expected/paper_values.json gate counts:", if (same) "MATCH" else "MISMATCH", "\n")
  if (!same) status <- 1L
}
cat(if (status == 0) "GATE PASS\n" else "GATE FAIL\n")
quit(status = status)
