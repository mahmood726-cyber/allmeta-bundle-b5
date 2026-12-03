# Reference: IPDfromKM::preprocess + IPDfromKM::getIPD (Guyot et al. 2012 as implemented in IPDfromKM 0.1.10),
# then survival::survfit on the reconstructed IPD.  Writes refs/oracle.json.  The numbers given to R are parsed
# from the same text the web page receives (curve_txt / risk_txt), so both sides start from identical doubles.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite); library(survival); library(IPDfromKM) })
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)

km_of <- function(time, status) {
  f <- survfit(Surv(time, status) ~ 1)
  med <- unname(summary(f)$table["median"])
  list(time = f$time, surv = f$surv, median = if (is.na(med)) NULL else med)
}

one <- function(cf) {
  cu <- parse_pairs(cf$curve_txt); rk <- parse_pairs(cf$risk_txt)
  maxy <- if (cf$scale == "percent") 100 else 1
  te <- if (is.null(cf$tot_events)) NULL else as.numeric(cf$tot_events)
  res <- tryCatch({
    setTimeLimit(elapsed = 120, transient = TRUE)
    on.exit(setTimeLimit(elapsed = Inf), add = TRUE)
    prep <- if (is.null(cf$trisk)) preprocess(dat = data.frame(cu$a, cu$b), totalpts = rk$b[1], maxy = maxy)
            else preprocess(dat = data.frame(cu$a, cu$b), trisk = rk$a, nrisk = rk$b, maxy = maxy)
    g <- suppressWarnings(getIPD(prep = prep, armID = 1, tot.events = te))
    list(prep = prep, g = g)
  }, error = function(e) list(error = conditionMessage(e)))
  if (!is.null(res$error)) return(list(id = cf$id, refused = TRUE, error = res$error))
  ipd <- res$g$IPD
  km <- km_of(ipd$time, ipd$status)
  pp <- res$prep$preprocessdat
  list(id = cf$id, refused = FALSE,
       ipd_time = as.numeric(ipd$time), ipd_status = as.integer(ipd$status),
       prep_time = as.numeric(pp$time), prep_surv = as.numeric(pp$surv),
       riskmat = as.list(res$g$riskmat),
       km_time = km$time, km_surv = km$surv, km_median = km$median)
}

t0 <- Sys.time()
refs <- lapply(corpus$configs, one)
names(refs) <- sapply(corpus$configs, `[[`, "id")
kref <- lapply(corpus$kprobes, function(k) { km <- km_of(unlist(k$ipd$time), unlist(k$ipd$status))
  list(id = k$id, km_time = km$time, km_surv = km$surv, km_median = km$median) })
names(kref) <- sapply(corpus$kprobes, `[[`, "id")
dir.create("refs", showWarnings = FALSE)
writeLines(toJSON(list(versions = list(IPDfromKM = as.character(packageVersion("IPDfromKM")), survival = as.character(packageVersion("survival"))),
                       configs = refs, kprobes = kref), auto_unbox = TRUE, digits = NA, null = "null", na = "null"), "refs/oracle.json")
cat(sprintf("oracle: %d configurations (%d refused by IPDfromKM) + %d KM probes in %.1f s\n", length(refs),
    sum(sapply(refs, function(r) isTRUE(r$refused))), length(kref), as.numeric(difftime(Sys.time(), t0, units = "secs"))))
