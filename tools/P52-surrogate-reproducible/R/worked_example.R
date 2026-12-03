# Worked example (PREREG section 7): Ovarian data shipped in Surrogate 3.4.3 (package licence GPL-2 | GPL-3; not CC BY;
# use pending Mahmood's decision). Builds corpus/worked_example.json and results/worked_example_stage1.csv /
# results/worked_example_package.json. Data are generated from the installed package at run time, not redistributed.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite); library(survival); library(Surrogate) })
check_versions()
data("Ovarian", package = "Surrogate")
g17 <- function(x) sprintf("%.17g", x)
cox1 <- function(time, ev, trt) {
  w <- NULL
  fit <- withCallingHandlers(coxph(Surv(time, ev) ~ trt, ties = "breslow"), warning = function(e) { w <<- conditionMessage(e); invokeRestart("muffleWarning") })
  list(b = unname(coef(fit)), se = unname(sqrt(diag(vcov(fit)))), warn = if (is.null(w)) "" else w)
}
st <- list()
for (cn in unique(Ovarian$Center)) {
  d <- Ovarian[Ovarian$Center == cn, ]
  n0 <- sum(d$Treat == 0); n1 <- sum(d$Treat == 1)
  row <- data.frame(centre = cn, n = nrow(d), n_ctrl = n0, n_exp = n1, logHR_PFS = NA, logHR_OS = NA, SE_OS = NA,
                    included = FALSE, reason = "", stringsAsFactors = FALSE)
  if (n0 < 3 || n1 < 3) { row$reason <- "fewer than 3 patients in an arm"; st[[length(st) + 1]] <- row; next }
  p <- cox1(d$Pfs, d$PfsInd, d$Treat); o <- cox1(d$Surv, d$SurvInd, d$Treat)
  row$logHR_PFS <- p$b; row$logHR_OS <- o$b; row$SE_OS <- o$se
  bad <- c(if (!all(is.finite(c(p$b, o$b, o$se)))) "non-finite estimate",
           if (any(abs(c(p$b, o$b)) > 5)) "abs(log HR) > 5",
           if (nzchar(p$warn) || nzchar(o$warn)) paste("coxph warning:", p$warn, o$warn))
  if (length(bad)) row$reason <- paste(bad, collapse = "; ") else row$included <- TRUE
  st[[length(st) + 1]] <- row
}
st <- do.call(rbind, st)
dir.create("results", showWarnings = FALSE)
write.csv(st, "results/worked_example_stage1.csv", row.names = FALSE)
inc <- st[st$included, ]
rows <- lapply(seq_len(nrow(inc)), function(i) list(label = paste0("Centre ", inc$centre[i]), s = g17(inc$logHR_PFS[i]),
                                                    f = g17(inc$logHR_OS[i]), se = g17(inc$SE_OS[i])))
txt <- paste(vapply(rows, function(r) paste(r$label, r$s, r$f, r$se, sep = ", "), ""), collapse = "\n")
writeLines(toJSON(list(list(id = "W1_ovarian_centres", group = "worked_example", text = txt, rows = rows,
  meta = list(source = "Surrogate 3.4.3 data(Ovarian)", centres_total = nrow(st), centres_included = nrow(inc)))),
  auto_unbox = TRUE, pretty = TRUE, digits = NA), "corpus/worked_example.json")
## package's own two-stage analysis (centre-size weights, the package default) and unweighted, descriptive
pk <- suppressWarnings(TwoStageSurvSurv(Dataset = Ovarian, Surr = Pfs, SurrCens = PfsInd, True = Surv, TrueCens = SurvInd,
                                        Treat = Treat, Trial.ID = Center, Weighted = TRUE))
pu <- suppressWarnings(TwoStageSurvSurv(Dataset = Ovarian, Surr = Pfs, SurrCens = PfsInd, True = Surv, TrueCens = SurvInd,
                                        Treat = Treat, Trial.ID = Center, Weighted = FALSE))
out <- list(centres_total = nrow(st), centres_included = nrow(inc), excluded = as.list(table(st$reason[!st$included])),
            TwoStageSurvSurv_weighted_R2ht = as.list(pk$R2.ht[1, ]), TwoStageSurvSurv_unweighted_R2ht = as.list(pu$R2.ht[1, ]),
            TwoStageSurvSurv_centres_used = nrow(pk$Results.Stage.1))
writeLines(toJSON(out, auto_unbox = TRUE, pretty = TRUE, digits = NA), "results/worked_example_package.json")
cat("worked example:", nrow(inc), "of", nrow(st), "centres included\n")
