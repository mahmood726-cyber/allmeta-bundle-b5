# Worked example (RADIANT-4, NCT01524783; registry values only).  Run after harness/worked_example.cjs:
#   node harness/worked_example.cjs app/fixed/index.html results/worked_example_ipd.json
#   Rscript --no-environ R/worked_example.R
# Scores the reconstruction against the registry record's own posted values: events per arm (posted total events)
# and the posted HR 0.48 (95% CI 0.35-0.67).  Medians are not posted in the record; the reconstructed medians are
# reported next to the linear interpolation of the posted KM points (the registry curve's own 0.5 crossing).
# Reconstructed data are pseudo-IPD: nothing here measures IPD-level accuracy.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite); library(survival) })
w <- fromJSON("results/worked_example_ipd.json", simplifyVector = FALSE)
c2 <- fromJSON("corpus/c2_inputs.json", simplifyVector = FALSE)
km_cross <- function(id) { a <- Filter(function(x) x$id == id, c2$arms)[[1]]
  t <- c(0, sapply(a$km_points, `[[`, "t")); S <- c(1, sapply(a$km_points, `[[`, "S")); i <- which(S <= 0.5)[1]
  if (is.na(i)) NA else t[i - 1] + (S[i - 1] - 0.5) / (S[i - 1] - S[i]) * (t[i] - t[i - 1]) }
cross <- c(km_cross("example:NCT01524783:OG000"), km_cross("example:NCT01524783:OG001"))
rows <- list()
for (m in names(w$methods)) {
  o <- w$methods[[m]]
  e <- matrix(unlist(o$ipd$exp), ncol = 2, byrow = TRUE); c <- matrix(unlist(o$ipd$ctl), ncol = 2, byrow = TRUE)
  d <- data.frame(time = c(e[, 1], c[, 1]), status = c(e[, 2], c[, 2]), x = c(rep(1, nrow(e)), rep(0, nrow(c))))
  f <- coxph(Surv(time, status) ~ x, data = d, ties = "breslow"); ci <- exp(confint(f))
  med <- unname(summary(survfit(Surv(time, status) ~ x, data = d))$table[, "median"])   # strata x=0 then x=1
  rows[[m]] <- data.frame(method = m, engine_method = o$method_used,
    events_exp = sum(e[, 2]), events_exp_posted = w$registry$arms[[1]]$total_events,
    events_ctl = sum(c[, 2]), events_ctl_posted = w$registry$arms[[2]]$total_events,
    hr_coxph = unname(exp(coef(f))), hr_lo = ci[1], hr_hi = ci[2], hr_engine = o$hr_engine,
    hr_posted = w$registry$hr$value, hr_posted_lo = w$registry$hr$ci_low, hr_posted_hi = w$registry$hr$ci_high,
    median_exp_interp = nz(o$median_interp[[1]]), median_ctl_interp = nz(o$median_interp[[2]]),
    median_exp_survfit = med[2], median_ctl_survfit = med[1],
    curve_crossing_exp = cross[1], curve_crossing_ctl = cross[2])
}
tab <- do.call(rbind, rows)
write.csv(tab, "results/worked_example.csv", row.names = FALSE)
print(tab[, c("method", "engine_method", "events_exp", "events_ctl", "hr_coxph", "hr_lo", "hr_hi", "median_exp_interp", "median_ctl_interp")], digits = 4)
d <- tab[tab$method == "default", ]; g <- tab[tab$method == "guyot", ]
hr2 <- round(c(d$hr_coxph, g$hr_coxph), 2)
ok <- all(hr2 %in% c(0.47, 0.48)) && round(d$median_exp_interp) == 11 && round(d$median_ctl_interp) == 4
summ <- sprintf("default (%s) HR %.3f (%.2f-%.2f), events %d/%d vs posted %d/%d, medians %.2f/%.2f; Guyot HR %.3f; posted HR %.2f (%.2f-%.2f)",
  d$engine_method, d$hr_coxph, d$hr_lo, d$hr_hi, d$events_exp, d$events_ctl, d$events_exp_posted, d$events_ctl_posted,
  d$median_exp_interp, d$median_ctl_interp, g$hr_coxph, d$hr_posted, d$hr_posted_lo, d$hr_posted_hi)
writeLines(toJSON(list(summary = summ, paper_claim_ok = ok,
  note = "PAPER.md: reconstructed HR 0.47-0.48 vs published 0.48; median 11/4 vs 11.0/3.9. Published medians not in the registry record (not verifiable here)."),
  auto_unbox = TRUE, pretty = TRUE), "results/worked_example.json")
cat(summ, "\n")
