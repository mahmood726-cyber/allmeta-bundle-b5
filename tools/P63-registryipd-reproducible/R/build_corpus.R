# Build the corpus.
#  * work/gold/<ds>.csv : true patient-level data for the repository's gold-standard configurations (non-cBioPortal),
#    from the repository's committed realipd/more/*.csv where present, otherwise from CRAN packages, written in the
#    Rdatasets layout the repository scripts parse (first column "rownames"; NA as NA).  Not committed (rebuilt).
#  * corpus/c2_inputs.json : reconstruction inputs (benchmark trials, examples, registry-style coarse summaries).
#  * corpus/aj_inputs.json : competing-risk configurations.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite); library(survival) })
UP <- "upstream"
dir.create("work/gold", recursive = TRUE, showWarnings = FALSE)

from_more <- c("gehan", "aidssi", "ebmt1", "ebmt3", "bnct", "udca2", "bmt", "tongue", "alloauto", "larynx", "burn",
               "hepatoCellular", "cgd", "bladder")
from_cran <- list(gbsg = c("survival", "gbsg"), veteran = c("survival", "veteran"), rotterdam = c("survival", "rotterdam"),
  pbc = c("survival", "pbc"), diabetic = c("survival", "diabetic"), nwtco = c("survival", "nwtco"),
  myeloid = c("survival", "myeloid"), retinopathy = c("survival", "retinopathy"), mgus2 = c("survival", "mgus2"),
  flchain = c("survival", "flchain"), nafld1 = c("survival", "nafld1"), cancer = c("survival", "cancer"),
  colon = c("survival", "colon"), kidtran = c("KMsurv", "kidtran"), pneumon = c("KMsurv", "pneumon"),
  bfeed = c("KMsurv", "bfeed"), prostateSurvival = c("asaur", "prostateSurvival"),
  pharmacoSmoking = c("asaur", "pharmacoSmoking"), melanoma = c("boot", "melanoma"))
src_tab <- data.frame(ds = character(), source = character())
for (ds in from_more) {
  file.copy(file.path(UP, "realipd", "more", paste0(ds, ".csv")), file.path("work/gold", paste0(ds, ".csv")), overwrite = TRUE)
  src_tab <- rbind(src_tab, data.frame(ds = ds, source = "repository realipd/more"))
}
for (ds in names(from_cran)) {
  pk <- from_cran[[ds]]
  d <- tryCatch(getExportedValue(pk[1], pk[2]), error = function(z) {   # lazy data, else data()
    e <- new.env(); utils::data(list = pk[2], package = pk[1], envir = e); get(pk[2], envir = e) })
  d <- as.data.frame(d)
  write.csv(cbind(rownames = seq_len(nrow(d)), d), file.path("work/gold", paste0(ds, ".csv")), row.names = FALSE, na = "NA")
  src_tab <- rbind(src_tab, data.frame(ds = ds, source = paste0("CRAN ", pk[1], " ", packageVersion(pk[1]), " ", pk[2])))
}
# recurrent -> first event (same rule as validate/prep_recurrent.js)
cgd <- read.csv("work/gold/cgd.csv", stringsAsFactors = FALSE)
fe <- do.call(rbind, lapply(split(cgd, cgd$id), function(r) { r <- r[order(r$enum), ]; ev <- which(r$status == 1)
  if (length(ev)) data.frame(time = r$tstop[ev[1]], status = 1, arm = r$treat[1]) else data.frame(time = r$tstop[nrow(r)], status = 0, arm = r$treat[1]) }))
fe <- fe[order(as.numeric(names(split(cgd, cgd$id)))), ]
write.csv(fe, "work/gold/cgd_fe.csv", row.names = FALSE, quote = FALSE)
bl <- read.csv("work/gold/bladder.csv", stringsAsFactors = FALSE); bl <- bl[bl$enum == 1, ]
write.csv(data.frame(time = bl$stop, status = bl$event, arm = bl$rx), "work/gold/bladder_fe.csv", row.names = FALSE, quote = FALSE)
write.csv(src_tab, "corpus/gold_sources.csv", row.names = FALSE)

# ---- gold-standard configurations (from validate/goldstandard.js, non-cBioPortal)
cfg <- fromJSON("corpus/gold_configs.json", simplifyVector = FALSE)
arm_rows <- function(c) {
  d <- read.csv(file.path("work/gold", paste0(c$ds, ".csv")), stringsAsFactors = FALSE, colClasses = "character")
  num <- function(x) suppressWarnings(as.numeric(x))
  ev <- function(s) if (!is.null(c$eventVal)) as.integer(s == c$eventVal) else as.integer(s >= 1)
  one <- function(v) { r <- d[d[[c$arm]] == v, ]; t <- num(r[[c$time]]); s <- num(r[[c$status]])
    k <- !is.na(t) & !is.na(s) & t > 0; t <- t[k]; s <- ev(s[k])
    if (length(t) > 2500) { idx <- floor((0:2499) * length(t) / 2500) + 1; t <- t[idx]; s <- s[idx] }
    list(time = t, status = s) }
  list(exp = one(c$exp), ctl = one(c$ctl))
}
coarse <- function(a, K = 8) {
  f <- survfit(Surv(a$time, a$status) ~ 1)
  tmax <- 0.95 * max(a$time)
  Sat <- function(t) { i <- findInterval(t + 1e-12, f$time); if (i == 0) 1 else f$surv[i] }
  pts <- list(list(t = 0, S = 1))
  for (i in 1:K) { t <- tmax * i / K; pts[[i + 1]] <- list(t = round(t, 2), S = round(Sat(t), 4)) }
  list(N = length(a$time), total_events = sum(a$status), follow_up_max = round(tmax, 2), km_points = pts, nar_points = list())
}
arms <- list(); trials <- list()
for (c in cfg) {
  if (!file.exists(file.path("work/gold", paste0(c$ds, ".csv")))) next
  ar <- arm_rows(c)
  if (length(ar$exp$time) < 20 || length(ar$ctl$time) < 20) next
  for (w in c("exp", "ctl")) arms[[length(arms) + 1]] <- c(list(id = paste0("gold:", c$ds, ":", w), source = "gold coarse summary"), coarse(ar[[w]]))
  trials[[length(trials) + 1]] <- list(id = paste0("gold:", c$ds), exp = paste0("gold:", c$ds, ":exp"), ctl = paste0("gold:", c$ds, ":ctl"))
}
for (f in sort(list.files(file.path(UP, "benchmark", "aact"), full.names = TRUE))) {
  b <- fromJSON(f, simplifyVector = FALSE); ids <- c()
  for (a in b$arms) { id <- paste0("bench:", b$nct_id, ":", a$arm_id); ids <- c(ids, id)
    arms[[length(arms) + 1]] <- list(id = id, source = "benchmark (synthetic)", N = a$N, total_events = a$total_events,
      follow_up_max = a$follow_up_max, km_points = a$km_points, nar_points = if (is.null(a$nar_points)) list() else a$nar_points) }
  trials[[length(trials) + 1]] <- list(id = paste0("bench:", b$nct_id), exp = ids[1], ctl = ids[2])
}
ex <- readLines(file.path(UP, "examples", "examples.js"), warn = FALSE, encoding = "UTF-8")
ex <- paste(ex, collapse = "\n"); ex <- sub("^[^=]*=", "", ex); ex <- sub(";\\s*$", "", ex)
ex <- fromJSON(ex, simplifyVector = FALSE)
for (k in names(ex)) { t <- ex[[k]]$trial; ids <- c()
  for (a in t$arms) { if (length(a$km_points) < 3) next
    id <- paste0("example:", t$nct_id, ":", a$arm_id); ids <- c(ids, id)
    arms[[length(arms) + 1]] <- list(id = id, source = paste0("examples.js ", k, if (grepl("^NCT", t$nct_id)) " (ClinicalTrials.gov)" else " (synthetic)"),
      N = a$N, total_events = a$total_events, follow_up_max = a$follow_up_max, km_points = a$km_points,
      nar_points = if (is.null(a$nar_points)) list() else a$nar_points) }
  if (length(ids) >= 2) trials[[length(trials) + 1]] <- list(id = paste0("example:", t$nct_id), exp = ids[1], ctl = ids[2]) }
writeLines(toJSON(list(arms = arms, trials = trials), auto_unbox = TRUE, digits = NA, null = "null", pretty = FALSE), "corpus/c2_inputs.json")

# ---- competing risks: aidssi (cause = status: 1 AIDS, 2 SI switch, 0 censored) + 10 seeded synthetic sets with ties
ai <- read.csv("work/gold/aidssi.csv", stringsAsFactors = FALSE)
ajc <- list(list(id = "aidssi:all", time = ai$time, cause = ai$status))
for (g in c("WW", "WM")) ajc[[length(ajc) + 1]] <- list(id = paste0("aidssi:", g), time = ai$time[ai$ccr5 == g], cause = ai$status[ai$ccr5 == g])
set.seed(63)
for (i in 1:10) { n <- sample(40:200, 1); ajc[[length(ajc) + 1]] <- list(id = paste0("synthetic:", i),
  time = as.numeric(sample(1:30, n, replace = TRUE)), cause = sample(0:2, n, replace = TRUE, prob = c(0.3, 0.45, 0.25))) }
writeLines(toJSON(list(configs = ajc), auto_unbox = TRUE, digits = NA), "corpus/aj_inputs.json")
cat(sprintf("corpus: %d gold files, c2 %d arms / %d trials, aj %d configurations\n", nrow(src_tab), length(arms), length(trials), length(ajc)))
