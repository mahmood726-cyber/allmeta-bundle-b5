# Worked example (PREREG section 3): QUEST trial (Qiliqiangxin vs placebo in HFrEF; Cheang et al., Nat Med 2024;
# PMC11333273; CC BY 4.0), Fig. 2a primary outcome (first HF hospitalisation or CV death).  Digitised coordinates
# (worked_example/digitised_*.csv, from trace.py) + the printed numbers at risk are reconstructed by the corrected
# web page (Node harness); R computes events per arm, KM medians and a Cox HR (QLQX vs placebo) on the pseudo-IPD.
# Pseudo-IPD: no IPD-level accuracy is claimed.  Writes results/worked_example.csv and .json.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite); library(survival); library(IPDfromKM) })
pub <- list(n = c(Placebo = 1555, QLQX = 1555), events = c(Placebo = 467, QLQX = 389), hr = 0.78, lcl = 0.68, ucl = 0.90)
risk <- list(t = seq(0, 35, by = 5), Placebo = c(1555, 1352, 1234, 845, 532, 226, 100, 2), QLQX = c(1555, 1398, 1293, 899, 567, 242, 119, 4))
app <- if (dir.exists("app/fixed")) "app/fixed" else "app/original"
res <- list()
for (src in c("colour", "x3")) {
  d <- read.csv(file.path("worked_example", paste0("digitised_", src, ".csv")))
  for (te in c(FALSE, TRUE)) {
    inp <- lapply(c("Placebo", "QLQX"), function(a) { x <- d[d$arm == a, ]; x <- x[order(x$time), ]
      list(id = a, curve_txt = paste(num15(x$time), num15(1 - x$cuminc), sep = ", ", collapse = "\n"),
           risk_txt = paste(num15(risk$t), num15(risk[[a]]), sep = ", ", collapse = "\n"),
           tot_events_txt = if (te) as.character(pub$events[[a]]) else "") })
    fi <- tempfile(fileext = ".json"); fo <- tempfile(fileext = ".json")
    writeLines(toJSON(inp, auto_unbox = TRUE, digits = NA), fi)
    stopifnot(system2("node", c("harness/run_one.cjs", app, fi, fo)) == 0)
    o <- fromJSON(fo, simplifyVector = FALSE)
    ipd <- do.call(rbind, lapply(o, function(r) { if (isTRUE(r$refused)) stop("page refused ", r$id, ": ", r$error)
      data.frame(arm = r$id, time = unlist(r$time), status = unlist(r$event)) }))
    ## identical-to-IPDfromKM check on the same inputs (Gate 1 already covers this; recorded for the example)
    same <- all(sapply(seq_along(inp), function(k) { cu <- parse_pairs(inp[[k]]$curve_txt)
      g <- suppressWarnings(getIPD(preprocess(data.frame(cu$a, cu$b), trisk = risk$t, nrisk = risk[[inp[[k]]$id]], maxy = 1), armID = 1,
             tot.events = if (te) pub$events[[inp[[k]]$id]] else NULL))$IPD
      p <- ipd[ipd$arm == inp[[k]]$id, ]; nrow(g) == nrow(p) && near(p$time, g$time) && all(p$status == g$status) }))
    ipd$arm <- factor(ipd$arm, levels = c("Placebo", "QLQX"))
    cx <- coxph(Surv(time, status) ~ arm, data = ipd); hr <- exp(c(coef(cx), confint(cx)))
    f <- survfit(Surv(time, status) ~ arm, data = ipd); med <- summary(f)$table[, "median"]
    s30 <- summary(f, times = 30, extend = TRUE)$surv
    res[[length(res) + 1]] <- data.frame(digitiser = src, tot_events_supplied = te, identical_to_IPDfromKM = same,
      n_placebo = sum(ipd$arm == "Placebo"), n_qlqx = sum(ipd$arm == "QLQX"),
      events_placebo = sum(ipd$status[ipd$arm == "Placebo"]), events_qlqx = sum(ipd$status[ipd$arm == "QLQX"]),
      pub_events_placebo = pub$events[["Placebo"]], pub_events_qlqx = pub$events[["QLQX"]],
      hr = unname(hr[1]), hr_lcl = unname(hr[2]), hr_ucl = unname(hr[3]), pub_hr = pub$hr, pub_lcl = pub$lcl, pub_ucl = pub$ucl,
      hr_within_published_ci = hr[1] >= pub$lcl && hr[1] <= pub$ucl,
      median_placebo = unname(med[1]), median_qlqx = unname(med[2]), cuminc30_placebo = 1 - s30[1], cuminc30_qlqx = 1 - s30[2])
  }
}
res <- do.call(rbind, res)
dir.create("results", showWarnings = FALSE)
write.csv(res, "results/worked_example.csv", row.names = FALSE)
writeLines(toJSON(res, dataframe = "rows", digits = NA, pretty = TRUE), "results/worked_example.json")
print(res[, c("digitiser", "tot_events_supplied", "identical_to_IPDfromKM", "events_placebo", "events_qlqx", "hr", "hr_lcl", "hr_ucl", "hr_within_published_ci", "median_placebo", "median_qlqx")], digits = 4)
