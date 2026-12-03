# Writes expected/paper_values.json from the result files (every number with its source file). Run after validate.R.
suppressPackageStartupMessages(library(jsonlite))
src <- function(value, file) list(value = value, source = file)
g <- fromJSON("results/gate_counts.json", simplifyVector = FALSE)
fails <- function(f) { ch <- read.csv(f, stringsAsFactors = FALSE); x <- table(ch$config[!ch$pass]); as.list(setNames(as.integer(x), names(x))) }
we <- fromJSON("captured/worked_example-fixed.json", simplifyVector = FALSE)$configs$W1_ovarian_centres$result
pk <- fromJSON("results/worked_example_package.json", simplifyVector = FALSE)
st <- read.csv("results/worked_example_stage1.csv", stringsAsFactors = FALSE)
inc <- st[st$included, ]
mc <- read.csv("results/montecarlo.csv")
pv <- list(
  gate = g,
  failing_checks_by_configuration = list(
    original_pre_registered = src(fails("results/checks-original-pre-registered.csv"), "results/checks-original-pre-registered.csv"),
    original_amended = src(fails("results/checks-original.csv"), "results/checks-original.csv"),
    fixed_pre_registered = src(fails("results/checks-fixed-pre-registered.csv"), "results/checks-fixed-pre-registered.csv")),
  corpus = list(configurations = src(length(fromJSON("corpus/corpus.json", simplifyVector = FALSE)), "corpus/corpus.json"),
                grid_sets = 96, edge_sets = 17),
  worked_example = list(
    data = "Surrogate 3.4.3 data(Ovarian); licence GPL-2 | GPL-3 (package); not CC BY; decision pending",
    centres_total = src(nrow(st), "results/worked_example_stage1.csv"),
    centres_included = src(nrow(inc), "results/worked_example_stage1.csv"),
    centres_with_identical_PFS_and_OS_logHR = src(sum(inc$logHR_PFS == inc$logHR_OS), "results/worked_example_stage1.csv"),
    page = src(we[c("k", "slope", "intercept", "r2_naive", "pearson", "Q", "df", "i2", "adj_degenerate", "ste", "loo_min", "loo_max")],
               "captured/worked_example-fixed.json"),
    page_r2_adj = src("refused (adj_degenerate TRUE: Q <= k - 1)", "captured/worked_example-fixed.json"),
    TwoStageSurvSurv_weighted_R2ht = src(pk$TwoStageSurvSurv_weighted_R2ht, "results/worked_example_package.json"),
    TwoStageSurvSurv_unweighted_R2ht = src(pk$TwoStageSurvSurv_unweighted_R2ht, "results/worked_example_package.json")),
  montecarlo = src(lapply(split(mc, seq_len(nrow(mc))), as.list), "results/montecarlo.csv"),
  app = list(original_commit = "72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1",
             fixed_commit = "a2d8eefb4e363c343bd72aac8c67705d9fc51583 (local branch f1000/p52-surrogate, not pushed)"))
names(pv$montecarlo$value) <- NULL
dir.create("expected", showWarnings = FALSE)
writeLines(toJSON(pv, auto_unbox = TRUE, pretty = TRUE, digits = NA, null = "null"), "expected/paper_values.json")
cat("expected/paper_values.json written\n")
