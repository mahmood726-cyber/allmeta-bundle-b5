# Failure attribution for the original page (post hoc, descriptive): each failing check is assigned to
# the first matching root cause below. Run after validate.R:  Rscript --no-environ R/attribution.R
ch <- read.csv("results/checks-original.csv", stringsAsFactors = FALSE)
f <- ch[ch$bucket == "gated" & !ch$pass, ]
ds <- sub("\\|.*$", "", sub(" S[0-9]+$", "", f$item)); meth <- ifelse(grepl("\\|", f$item), sapply(strsplit(f$item, "\\|"), `[`, 2), "")
cause <- with(f, ifelse(grepl("binary", ds) & grepl("^two_stage", category), "F1 binary log-OR: 0.5 added to every cell of every study",
  ifelse(grepl("ties", ds), "F5 Cox fit: tied times not handled (neither Efron nor Breslow)",
  ifelse(grepl("^two_stage", category) & quantity %in% c("pi_lb", "pi_ub"), "F4+F3 prediction interval: t with k-2 df, and wrong t quantile",
  ifelse(category == "two_stage_hksj" & quantity %in% c("ci_lb", "ci_ub"), "F3 t quantile for the wrong tail probability",
  ifelse(category == "two_stage_hksj" & quantity == "se", "F6 HKSJ: reported SE is the unadjusted one",
  ifelse(category == "two_stage" & quantity == "pval" & meth %in% c("FE", "DL", "HE", "SJ"), "F2 normal CDF approximation (error up to 7.5e-8)",
  ifelse(grepl("^two_stage", category) & meth %in% c("REML", "ML", "PM"), "F7 REML/ML Fisher scoring stopped at a tau2 step of 1e-5",
  ifelse(category == "one_stage_lmm" & quantity %in% c("pi_lb", "pi_ub"), "F8a one-stage continuous PI with z",
  ifelse(category == "one_stage_lmm", "F8b one-stage continuous fit not at the ML estimate (EM + clamped covariance)",
  ifelse(category == "one_stage_glmm", "F9 one-stage binary PQL: tau2 = 0 boundary not reached (EM stopped at 50 iterations)",
  "unattributed")))))))))))
tab <- as.data.frame(table(cause), stringsAsFactors = FALSE); names(tab) <- c("cause", "failing_checks")
write.csv(tab, "results/failure_attribution.csv", row.names = FALSE)
print(tab, row.names = FALSE); cat("total failing:", nrow(f), "\n")
if (any(tab$cause == "unattributed")) quit(status = 1)
