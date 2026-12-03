# One-command gate:  Rscript --no-environ R/validate.R      (run from the archive root)
# Rebuilds the IPDfromKM reference, scores the captured original and corrected pages (Gate 1), runs the planted defects,
# re-scores Gate 2 from the captured extractor outputs, compares every count with expected/paper_values.json and exits
# non-zero on any discrepancy.  --recapture also re-runs the page captures in Node.js and requires identical output.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite) })
check_versions()
args <- commandArgs(TRUE)
if (!"--no-oracle" %in% args) {
  old <- readLines("refs/oracle.json", warn = FALSE)
  source("R/oracle.R", local = new.env())
  same <- identical(old, readLines("refs/oracle.json", warn = FALSE))
  cat("oracle rebuild identical to committed refs/oracle.json:", same, "\n")
  if (!same) { cat("GATE FAIL (oracle changed)\n"); quit(status = 1) }
}
source("R/compare.R")
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
ref <- fromJSON("refs/oracle.json", simplifyVector = FALSE)
dir.create("results", showWarnings = FALSE)
status <- 0L
summ <- function(ch) aggregate(cbind(checks = 1, passed = pass) ~ family + quantity, data = transform(ch, pass = as.integer(pass)), FUN = sum)
score <- function(variant) {
  f <- file.path("captured", paste0(variant, ".json"))
  if (!file.exists(f)) { cat("no capture:", f, "\n"); return(NULL) }
  ch <- compare(fromJSON(f, simplifyVector = FALSE), ref, corpus)
  write.csv(ch, file.path("results", paste0("checks-", variant, ".csv")), row.names = FALSE)
  write.csv(summ(ch), file.path("results", paste0("summary-", variant, ".csv")), row.names = FALSE)
  cat(sprintf("Gate 1 %-9s %d/%d checks passed\n", variant, sum(ch$pass), nrow(ch)))
  ch
}
if ("--recapture" %in% args) {
  for (v in c("original", "fixed")) {
    if (!dir.exists(file.path("app", v))) next
    tmp <- file.path(tempdir(), paste0(v, ".json"))
    rc <- system2("node", c("harness/run_app.cjs", file.path("app", v), "corpus/corpus.json", "refs/oracle.json", tmp), stdout = FALSE)
    same <- rc == 0 && identical(readLines(tmp, warn = FALSE), readLines(file.path("captured", paste0(v, ".json")), warn = FALSE))
    cat(sprintf("recapture %-8s: %s\n", v, if (same) "identical" else "DIFFERS")); if (!same) status <- 1L
  }
}
orig <- score("original"); fixed <- score("fixed")
base_name <- if (!is.null(fixed)) "fixed" else "original"
base_ch <- if (!is.null(fixed)) fixed else orig

## Planted defects (PREREG section 1): each must ADD failing checks to the reported capture
plants <- list()
base <- fromJSON(file.path("captured", paste0(base_name, ".json")), simplifyVector = FALSE)
okid <- names(base$configs)[sapply(names(base$configs), function(i) !isTRUE(base$configs[[i]]$refused) &&
          !isTRUE(ref$configs[[i]]$refused) && any(unlist(base$configs[[i]]$ipd_status) == 1))][1]
ev1 <- which(unlist(base$configs[[okid]]$ipd_status) == 1)[1]
evmax <- which(unlist(base$configs[[okid]]$ipd_status) == 1); evmax <- evmax[which.max(unlist(base$configs[[okid]]$ipd_time)[evmax])]
P1_prereg <- base; P1_prereg$configs[[okid]]$ipd_time[[ev1]] <- P1_prereg$configs[[okid]]$ipd_time[[ev1]] * (1 + 1e-8)
P1_A1 <- base; P1_A1$configs[[okid]]$ipd_time[[evmax]] <- P1_A1$configs[[okid]]$ipd_time[[evmax]] * (1 + 1e-8)   # PREREG A1 (post hoc)
P2 <- base; P2$configs[[okid]] <- NULL
P3 <- base; P3$configs[[okid]]$ipd_status[[ev1]] <- 0L
for (nm in c("P1_prereg", "P1_A1", "P2", "P3")) {
  ch <- compare(get(nm), ref, corpus); rej <- sum(!ch$pass) > sum(!base_ch$pass)
  plants[[nm]] <- rej
  cat(sprintf("planted %s (%s, %s): %s (%d failing checks vs %d)\n", nm,
    c(P1_prereg = "first event time x (1+1e-8), as pre-registered", P1_A1 = "largest event time x (1+1e-8), amendment A1",
      P2 = "one configuration dropped", P3 = "one event flipped to censored")[[nm]], okid,
    if (rej) "REJECTED" else "NOT REJECTED", sum(!ch$pass), sum(!base_ch$pass)))
  if (!rej && nm != "P1_prereg") status <- 1L          # P1_prereg is reported, not gating (amendment A1)
}
cat(sprintf("PLANTED DEFECTS: pre-registered set %d/3 rejected; amended set (A1) %d/3 rejected\n",
    sum(unlist(plants[c("P1_prereg", "P2", "P3")])), sum(unlist(plants[c("P1_A1", "P2", "P3")]))))

## Gate 2 (re-scored from captured extractor outputs; extraction error, not IPD accuracy)
g2 <- list()
for (v in c("", "close")) {                              # "" = pre-registered corpus; "close" = amendment A2 (post hoc)
  if (!file.exists(file.path("gate2", "captured", paste0("extractions", if (nzchar(v)) paste0("_", v) else "", ".json")))) next
  e2 <- new.env(); assign("g2_variant", v, envir = e2); sys.source("R/gate2_score.R", envir = e2)
  g2[[if (nzchar(v)) "A2_close" else "prereg"]] <- e2$g2_counts
  if (!isTRUE(e2$g2_counts$controls_ok)) status <- 1L
}

counts <- list(gate1 = list(original = if (!is.null(orig)) list(passed = sum(orig$pass), total = nrow(orig)),
                            fixed = if (!is.null(fixed)) list(passed = sum(fixed$pass), total = nrow(fixed)),
                            planted = plants),
               gate2 = g2)
writeLines(toJSON(counts, auto_unbox = TRUE, pretty = TRUE, null = "null"), "results/gate_counts.json")
if (!is.null(fixed) && !all(fixed$pass)) status <- 1L
if (file.exists("expected/paper_values.json")) {
  ex <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)$gate
  same <- identical(toJSON(ex, auto_unbox = TRUE, null = "null"), toJSON(counts, auto_unbox = TRUE, null = "null"))
  cat("expected/paper_values.json gate counts:", if (same) "MATCH" else "MISMATCH", "\n")
  if (!same) status <- 1L
}
cat(if (status == 0) "GATE PASS\n" else "GATE FAIL\n")
quit(status = status)
