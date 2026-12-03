# Builds corpus/corpus.json (synthetic NPH survival networks with known truth) and results/oracle-selfcheck-S1.csv.
#   Rscript --no-environ R/build_corpus.R [outfile]
source("R/common.R"); check_versions()
suppressPackageStartupMessages({ library(survival); library(jsonlite) })
args <- commandArgs(TRUE); OUT <- if (length(args)) args[1] else "corpus/corpus.json"
set.seed(20261103)

source("R/sim.R")
# S1 self-check: survSplit totals vs survival::pyears on the same IPD
s1_rows <- list()
selfcheck_S1 <- function(id, ipd, ag, cuts) {
  ipd$ti <- tcut(rep(0, nrow(ipd)), breaks = cuts, labels = as.character(seq_len(length(cuts) - 1)))
  py <- pyears(Surv(time, status) ~ interaction(study, treatment, drop = TRUE, sep = "|") + ti, data = ipd, scale = 1)
  key <- paste(ag$study, ag$treatment, sep = "|")
  pe <- py$event[cbind(key, as.character(ag$interval))]; pp <- py$pyears[cbind(key, as.character(ag$interval))]
  s1_rows[[id]] <<- data.frame(case = id, rows = nrow(ag), events_equal = all(pe == ag$events),
                              max_ptime_relerr = max(relerr(ag$ptime, pp)), pass = all(pe == ag$events) && max(relerr(ag$ptime, pp)) <= TOL)
}
network <- function(id, design, cuts, baseh, th, n = 200, re_sd = 0, fu = list()) {
  ipd <- do.call(rbind, lapply(seq_along(design), function(i) {
    st <- sprintf("t%02d", i); arms <- sort(design[[i]])
    f <- if (!is.null(fu[[st]])) fu[[st]] else NULL
    if (!is.null(f)) f <- setNames(sapply(arms, function(a) if (!is.null(f[[a]])) f[[a]] else max(cuts)), arms)
    sim_trial(st, arms, n, cuts, baseh, th, re_sd, f)
  }))
  ag <- aggregate_ipd(ipd, cuts); selfcheck_S1(id, ipd, ag, cuts); ag
}
rep_design <- function(...) { x <- list(...); unlist(lapply(x, function(p) rep(list(p[[1]]), p[[2]])), recursive = FALSE) }
STAR <- rep_design(list(c("A", "B"), 2), list(c("A", "C"), 2), list(c("A", "D"), 2))
LOOP <- rep_design(list(c("A", "B"), 3), list(c("A", "C"), 3), list(c("B", "C"), 2), list(c("C", "D"), 2), list(c("A", "D"), 1))
MULTI <- c(list(c("A", "B", "C"), c("A", "B", "C", "D")),
           rep_design(list(c("A", "B"), 2), list(c("A", "C"), 1), list(c("B", "D"), 1), list(c("C", "D"), 1)))
truth_json <- function(th, cuts) setNames(lapply(seq_len(ncol(th)), function(j) as.list(th[-1, j])), as.character(seq_len(length(cuts) - 1)))

cases <- list()
add <- function(id, desc, rows, cc = 0.5, truth = NULL, expect = list()) {
  rows$ptime <- as.numeric(sprintf("%.2f", rows$ptime))
  rows$interval <- as.character(rows$interval)
  rows <- rows[rows$ptime > 0, c("study", "treatment", "interval", "events", "ptime")]
  rownames(rows) <- NULL
  text <- paste(rows$study, rows$treatment, rows$interval, rows$events, sprintf("%.2f", rows$ptime), sep = ", ", collapse = "\n")
  cases[[length(cases) + 1]] <<- list(id = id, desc = desc, cc = as.list(cc), models = list("fe", "re"), rows = rows, text = text,
                                      truth = truth, expect = expect)
}
add("C01", "star PH, k=2 per comparison", network("C01", STAR, CUT3, BASEH3, TH_PH), truth = truth_json(TH_PH, CUT3))
add("C02", "star non-PH", network("C02", STAR, CUT3, BASEH3, TH_NPH), truth = truth_json(TH_NPH, CUT3))
c03 <- network("C03", LOOP, CUT3, BASEH3, TH_PH)
add("C03", "loop PH", c03, truth = truth_json(TH_PH, CUT3))
add("C04", "loop non-PH", network("C04", LOOP, CUT3, BASEH3, TH_NPH), truth = truth_json(TH_NPH, CUT3))
add("C05", "multi-arm (3-arm + 4-arm) PH", network("C05", MULTI, CUT3, BASEH3, TH_PH), truth = truth_json(TH_PH, CUT3))
add("C06", "multi-arm non-PH with heterogeneity", network("C06", MULTI, CUT3, BASEH3, TH_NPH, re_sd = 0.25), truth = truth_json(TH_NPH, CUT3))
add("C07", "loop with heterogeneity, 4 intervals", network("C07", LOOP, CUT4, BASEH4, TH4, re_sd = 0.3), truth = truth_json(TH4, CUT4))
# C08: identical trials within each comparison of a star -> Q = 0, tau^2 = 0
c08 <- do.call(rbind, lapply(1:2, function(iv) rbind(
  data.frame(study = c("t01", "t01", "t02", "t02"), treatment = c("A", "B", "A", "B"), interval = iv,
             events = c(30, 20, 30, 20) + iv, ptime = c(1000, 1000, 1000, 1000) - 100 * iv),
  data.frame(study = c("t03", "t03", "t04", "t04"), treatment = c("A", "C", "A", "C"), interval = iv,
             events = c(25, 31, 25, 31) - iv, ptime = c(800, 800, 800, 800) - 50 * iv))))
add("C08", "tau^2 = 0 (identical trials per comparison)", c08)
add("C09", "two treatments, two trials", network("C09", rep_design(list(c("A", "B"), 2)), CUT3, BASEH3, TH_NPH), truth = truth_json(TH_NPH[1:2, ], CUT3))
add("C10", "disconnected network (A-B and C-D only)", network("C10", rep_design(list(c("A", "B"), 2), list(c("C", "D"), 2)), CUT3, BASEH3, TH_PH),
    expect = list(refused = list("1", "2", "3")))
add("C11", "single arm of one trial in interval 3", network("C11", LOOP, CUT3, BASEH3, TH_PH, fu = list(t07 = list(C = 12))),
    truth = truth_json(TH_PH, CUT3))
D12 <- rep_design(list(c("A", "B"), 2), list(c("A", "C"), 2), list(c("B", "C"), 2), list(c("B", "D"), 2), list(c("C", "D"), 1))
FU12 <- setNames(lapply(1:4, function(i) list(A = 12, B = 12, C = 12)), sprintf("t%02d", 1:4))
add("C12", "network-wide reference A absent from interval 3", network("C12", D12, CUT3, BASEH3, TH_NPH, fu = FU12), truth = truth_json(TH_NPH, CUT3))
c13 <- network("C13", rep_design(list(c("A", "B"), 2), list(c("A", "C"), 2), list(c("B", "C"), 1)), CUT3, BASEH3, TH_PH)
c13$events[c13$study == "t02" & c13$treatment == "B" & c13$interval == 1] <- 0
add("C13", "zero-event arm in interval 1", c13, cc = c(0.5, 0), expect = list(refused_cc0 = list("1")))
add("C14", "C03 data with cc = 0.1 and cc = 0", c03, cc = c(0.1, 0), truth = truth_json(TH_PH, CUT3))
ex <- read.csv(text = "study,treatment,interval,events,ptime
s1,A,1,40,1000
s1,B,1,30,1000
s2,A,1,45,900
s2,C,1,20,900
s3,B,1,28,850
s3,C,1,22,800
s1,A,2,20,800
s1,B,2,35,800
s2,A,2,25,700
s2,C,2,30,700
s3,B,2,33,650
s3,C,2,24,600", strip.white = TRUE)
add("C15", "the page's built-in example", ex)

dir.create(dirname(OUT), showWarnings = FALSE, recursive = TRUE)
writeLines(toJSON(list(seed = 20261103, cases = cases), dataframe = "rows", auto_unbox = TRUE, digits = NA, pretty = TRUE), OUT, useBytes = TRUE)
dir.create("results", showWarnings = FALSE)
s1 <- do.call(rbind, s1_rows); write.csv(s1, if (length(args) > 1) args[2] else "results/oracle-selfcheck-S1.csv", row.names = FALSE)
cat(sprintf("corpus: %d cases, %d rows; S1 self-check %d/%d\n", length(cases), sum(sapply(cases, function(x) nrow(x$rows))), sum(s1$pass), nrow(s1)))
