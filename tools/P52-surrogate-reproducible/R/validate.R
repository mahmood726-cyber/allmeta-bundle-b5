# One-command gate:  Rscript --no-environ R/validate.R      (run from the archive root)
# Rebuilds the R reference, scores the captured original and corrected pages, runs the planted defects, scores the
# worked example, compares the counts with expected/paper_values.json and exits non-zero on any discrepancy.
# --recapture also re-runs the page captures in Node.js and requires byte-identical output.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite) })
check_versions()
args <- commandArgs(TRUE)
if (file.exists("COMMIT")) cat("archive copy commit:", readLines("COMMIT", warn = FALSE)[1], "\n")
if (!"--no-oracle" %in% args) source("R/oracle.R", local = new.env())
source("R/compare.R")
status <- 0L
dir.create("results", showWarnings = FALSE)
summ <- function(ch) aggregate(cbind(checks = 1, passed = pass) ~ quantity, data = transform(ch, pass = as.integer(pass)), FUN = sum)
variants <- c("original", "fixed")
score <- function(variant, corpus_file, ref_file, tag, A2 = TRUE, rules = "amended") {
  f <- file.path("captured", paste0(tag, variant, ".json"))
  if (!file.exists(f)) return(NULL)
  ch <- compare(fromJSON(f, simplifyVector = FALSE), fromJSON(ref_file, simplifyVector = FALSE),
                fromJSON(corpus_file, simplifyVector = FALSE), A2 = A2)
  sfx <- if (rules == "amended") "" else paste0("-", rules)
  write.csv(ch, file.path("results", paste0("checks-", tag, variant, sfx, ".csv")), row.names = FALSE)
  write.csv(summ(ch), file.path("results", paste0("summary-", tag, variant, sfx, ".csv")), row.names = FALSE)
  cat(sprintf("%-28s %-22s %d/%d checks passed (%d ties listed)\n", paste0(tag, variant), paste0("[", rules, " rules]"),
              sum(ch$pass), nrow(ch), sum(ch$tie)))
  ch
}
if ("--recapture" %in% args) {
  for (v in variants) for (cp in list(c("", "corpus/corpus.json"), c("worked_example-", "corpus/worked_example.json"))) {
    ref_cap <- file.path("captured", paste0(cp[1], v, ".json"))
    if (!dir.exists(file.path("app", v)) || !file.exists(cp[2]) || !file.exists(ref_cap)) next
    tmp <- file.path(tempdir(), paste0(cp[1], v, ".json"))
    rc <- system2("node", c("harness/run_app.cjs", file.path("app", v), cp[2], tmp), stdout = FALSE)
    same <- rc == 0 && identical(readLines(tmp, warn = FALSE), readLines(ref_cap, warn = FALSE))
    cat(sprintf("recapture %-24s: %s\n", paste0(cp[1], v), if (same) "identical" else "DIFFERS")); if (!same) status <- 1L
  }
}
ref <- fromJSON("refs/oracle.json", simplifyVector = FALSE)
self <- oracle_selfchecks(ref)
write.csv(self, "results/oracle-selfchecks.csv", row.names = FALSE)
cat(sprintf("oracle self-checks (app-independent): %d/%d\n", sum(self$pass), nrow(self)))
if (!all(self$pass)) status <- 1L
pre <- lapply(setNames(variants, variants), function(v) score(v, "corpus/corpus.json", "refs/oracle_prereg.json", "", A2 = FALSE, rules = "pre-registered"))
res <- lapply(setNames(variants, variants), function(v) score(v, "corpus/corpus.json", "refs/oracle.json", ""))
if (is.null(res$original)) { cat("MISSING capture: captured/original.json\n"); status <- 1L }
best <- if (!is.null(res$fixed)) "fixed" else "original"
if (!is.null(res[[best]]) && !all(res[[best]]$pass)) status <- 1L

## Planted defects: each must add failures to the capture that otherwise passes
plants <- list()
base_f <- file.path("captured", paste0(best, ".json"))
if (file.exists(base_f)) {
  base <- fromJSON(base_f, simplifyVector = FALSE); bch <- res[[best]]
  ids <- names(base$configs)
  okid <- ids[sapply(ids, function(i) { r <- base$configs[[i]]$result; !is.null(r) && is.numeric(r$slope) && r$slope != 0 &&
    identical(r$adj_degenerate, FALSE) })]
  tgt <- okid[1]
  P1 <- base; P1$configs[[tgt]]$result$slope <- P1$configs[[tgt]]$result$slope * (1 + 1e-8)
  P2 <- base; P2$configs[[tgt]] <- NULL
  P3 <- base; P3$configs[[tgt]]$result$adj_degenerate <- TRUE; P3$configs[[tgt]]$result["r2_adj"] <- list(NULL)
  lab <- c(P1 = "slope x (1+1e-8)", P2 = "one configuration dropped", P3 = "relabelled degenerate, r2_adj null")
  corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
  for (nm in names(lab)) {
    ch <- compare(get(nm), ref, corpus); rej <- sum(!ch$pass) > sum(!bch$pass)
    plants[[nm]] <- rej
    cat(sprintf("planted %s (%s, target %s, on %s): %s (%d failing checks)\n", nm, lab[[nm]], tgt, best,
                if (rej) "REJECTED" else "NOT REJECTED", sum(!ch$pass)))
    if (!rej) status <- 1L
  }
  cat(sprintf("PLANTED DEFECTS: %d/%d rejected\n", sum(unlist(plants)), length(plants)))
}

## Worked example (PREREG section 7; reported separately from the main gate)
we <- NULL
if (file.exists("corpus/worked_example.json")) {
  wref <- "refs/oracle_worked_example.json"
  we <- lapply(setNames(variants, variants), function(v) score(v, "corpus/worked_example.json", wref, "worked_example-"))
  wsel <- oracle_selfchecks(fromJSON(wref, simplifyVector = FALSE))
  cat(sprintf("worked-example oracle self-checks: %d/%d\n", sum(wsel$pass), nrow(wsel)))
  if (!all(wsel$pass)) status <- 1L
  if (!is.null(we[[best]]) && !all(we[[best]]$pass)) status <- 1L
}

cnt <- function(ch) if (is.null(ch)) NULL else list(passed = sum(ch$pass), total = nrow(ch), ties = sum(ch$tie))
counts <- list(pre_registered_rules = list(original = cnt(pre$original), fixed = cnt(pre$fixed)),
               amended_rules_A1_A2 = list(original = cnt(res$original), fixed = cnt(res$fixed)),
               oracle_selfchecks = list(passed = sum(self$pass), total = nrow(self)), planted = plants,
               worked_example = if (!is.null(we)) list(original = cnt(we$original), fixed = cnt(we$fixed)) else NULL)
writeLines(toJSON(counts, auto_unbox = TRUE, pretty = TRUE, null = "null"), "results/gate_counts.json")
if (file.exists("expected/paper_values.json")) {
  ex <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)$gate
  same <- identical(toJSON(ex, auto_unbox = TRUE, null = "null"), toJSON(counts, auto_unbox = TRUE, null = "null"))
  cat("expected/paper_values.json gate counts:", if (same) "MATCH" else "MISMATCH", "\n")
  if (!same) status <- 1L
}
cat(if (status == 0) "GATE PASS\n" else "GATE FAIL\n")
quit(status = status)
