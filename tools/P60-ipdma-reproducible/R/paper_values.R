# Collects every headline number with its source file -> expected/paper_values.json
# Run after validate.R and attribution.R:  Rscript --no-environ R/paper_values.R
source("R/common.R")
suppressPackageStartupMessages(library(jsonlite))
gate <- fromJSON("results/gate_counts.json", simplifyVector = FALSE)
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
ref <- fromJSON("refs/oracle.json", simplifyVector = FALSE)
chf <- read.csv("results/checks-fixed.csv", stringsAsFactors = FALSE)
cho <- read.csv("results/checks-original.csv", stringsAsFactors = FALSE)
attr <- read.csv("results/failure_attribution.csv", stringsAsFactors = FALSE)
reld <- function(ch, cat) { x <- ch[ch$category == cat, ]; max(abs(x$app - x$ref) / pmax(1, abs(x$ref))) }
desc <- t(sapply(names(ref$glmm), function(id) c(abs(ref$glmm[[id]]$est - ref$glmm_descriptive[[id]]$laplace_est),
                                                abs(ref$glmm[[id]]$est - ref$glmm_descriptive[[id]]$agq20_est))))
byq <- aggregate(cbind(checks = 1, passed = as.integer(pass)) ~ category, data = cho[cho$bucket == "gated", ], FUN = sum)
pv <- list(
  gate = gate,
  gate_source = "results/gate_counts.json (written by R/validate.R)",
  intermediate_fixed_v1 = list(commit = "c90874e2dd6e6f2cca563b576c271d3d7d9a1c8c", numeric = "3711/3754", spec = "17/17",
                               note = "first fix commit, before the one-stage continuous ML fix", source = "results/history/validate_fixed_v1_c90874e.txt"),
  commits = list(allmeta_original = "93870dbcf0aa25e478868f9526d2cc7ed3c01be2", page_last_commit = "6036f3b6c1fd404b6da7916460faa8b3ebaf56bc",
                 allmeta_fixed_branch = "f1000/p60-ipdma", allmeta_fixed = "39e56f29530d69fd1cda754253c4ffd6e1fed04b",
                 legacy_repo = "ipd-meta-analysis-pro", legacy = "5c783ae2453c0af8201abc143ad9a7bd0255edd9", source = "app/SOURCE_SHA256"),
  corpus = list(two_stage_datasets = length(corpus$two_stage), two_stage_configurations = length(corpus$configs),
                one_stage_continuous_datasets = length(corpus$lmm), one_stage_binary_datasets = length(corpus$glmm),
                patient_rows = sum(sapply(c(corpus$two_stage, corpus$lmm, corpus$glmm), function(d) length(d$rows$study))),
                base_seed = corpus$base_seed, source = "corpus/corpus.json (R/build_corpus.R)"),
  original_by_category = setNames(lapply(seq_len(nrow(byq)), function(i) paste0(byq$passed[i], "/", byq$checks[i])), byq$category),
  original_by_category_source = "results/checks-original.csv",
  failure_attribution = setNames(as.list(attr$failing_checks), attr$cause),
  failure_attribution_source = "results/failure_attribution.csv (R/attribution.R; first matching cause, post hoc)",
  fixed_max_rel_diff = list(two_stage = reld(chf, "two_stage"), two_stage_hksj = reld(chf, "two_stage_hksj"),
                            two_stage_study = reld(chf, "two_stage_study"), one_stage_lmm = reld(chf, "one_stage_lmm"),
                            one_stage_glmm = reld(chf, "one_stage_glmm"), source = "results/checks-fixed.csv"),
  descriptive = list(pql_vs_glmer_laplace_max_abs_logOR = max(desc[, 1]), pql_vs_glmer_agq20_max_abs_logOR = max(desc[, 2]),
                     metafor_default_threshold_max_rel_tau2_gap = ref$descriptive$metafor_default_threshold_max_rel_tau2_gap,
                     lme4_singular_fits = sum(sapply(ref$lmm, function(r) isTRUE(r$singular))), source = "refs/oracle.json (R/oracle.R)"),
  app_regression_tests = list(original = "2/22 pass", fixed_v1 = "21/22 pass", fixed = "22/22 pass",
                              source = "tests_app/output_original.txt, tests_app/output_fixed_v1.txt, tests_app/output_fixed.txt"),
  legacy_page = list(note = "loads dev/modules/export_schema_module.js, which is not in its repository; runAnalysis() then throws (normalizeResultsSchema is not defined) and OneStageGLMM is absent",
                     harness_errors = 360, source = "captured/legacy.json"),
  worked_example = list(status = "none", reason = "no IPD dataset with a confirmed CC BY (or equivalent open) licence was available without a download; candidate needing a decision: metadat::dat.huber2000 (601 patients, 5 trials; metadat package licence GPL (>= 2); licence of the source article, Int J Immunopharmacol 2000, not confirmed)")
)
dir.create("expected", showWarnings = FALSE)
writeLines(toJSON(pv, auto_unbox = TRUE, pretty = TRUE, digits = NA), "expected/paper_values.json")
cat("expected/paper_values.json written\n")
