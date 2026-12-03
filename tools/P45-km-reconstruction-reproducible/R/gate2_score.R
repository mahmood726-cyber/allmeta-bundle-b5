# Gate 2 scoring (PREREG section 2): extraction error of each extractor's curves against the true KM of the IPD the
# figure was drawn from.  Extraction error, not IPD accuracy.  Usage (from archive root):
#   Rscript --no-environ R/gate2_score.R [variant]     variant "" = pre-registered corpus, "close" = amendment A2
# Defines g2_counts (list) when sourced; writes results/gate2<variant>-curves.csv and -summary.csv.
suppressPackageStartupMessages({ library(jsonlite); library(survival) })
if (!exists("TOL")) source("R/common.R")
g2_variant <- if (exists("g2_variant")) g2_variant else { a <- commandArgs(TRUE); if (length(a)) a[1] else "" }
sfx <- if (nzchar(g2_variant)) paste0("_", g2_variant) else ""
truth <- fromJSON(file.path("gate2", paste0("truth", sfx, ".json")), simplifyVector = FALSE)
caps <- fromJSON(file.path("gate2", "captured", paste0("extractions", sfx, ".json")), simplifyVector = FALSE)$figures
THR <- 0.01; NG <- 1000

step_at <- function(t, s, at) {                       # right-continuous; minimum survival at tied times; 1 before first
  t <- unlist(t); s <- unlist(s)
  if (!length(t)) return(rep(NA_real_, length(at)))
  o <- order(t); t <- t[o]; s <- s[o]
  ag <- tapply(s, t, min); tt <- as.numeric(names(ag)); ss <- as.numeric(ag)
  i <- findInterval(at, tt); ifelse(i == 0, 1, ss[pmax(i, 1)])
}
true_km <- function(a) { f <- survfit(Surv(unlist(a$time), unlist(a$status)) ~ 1); list(t = f$time, s = f$surv, tmax = max(unlist(a$time))) }
med_time <- function(grid, s) { i <- which(s <= 0.5)[1]; if (is.na(i)) NA_real_ else grid[i] }
label_role <- function(x, arm) {                      # extractor's own label -> true arm name, or NA
  if (x == "X1") { r <- arm$role; if (is.null(r)) return(NA_character_); return(c("Control", "Experimental")[r + 1]) }
  if (x == "X2") { l <- tolower(paste(arm$identity, "")); if (grepl("control", l)) return("Control"); if (grepl("experimental", l)) return("Experimental"); return(NA_character_) }
  NA_character_
}

score_curve <- function(ex, tk, H) {
  T <- min(H, tk$tmax); grid <- seq(0, T, length.out = NG)
  st <- step_at(tk$t, tk$s, grid); se <- step_at(ex$time, ex$surv, grid)
  e <- abs(se - st); lm <- sapply(c(0.25, 0.5, 0.75), function(p) { g <- p * T; abs(step_at(ex$time, ex$surv, g) - step_at(tk$t, tk$s, g)) })
  mt <- med_time(grid, st); me <- med_time(grid, se)
  list(iae = mean(e), maxerr = max(e), lm25 = lm[1], lm50 = lm[2], lm75 = lm[3],
       med_err = if (is.na(mt) && is.na(me)) 0 else if (is.na(mt) || is.na(me)) NA_real_ else abs(me - mt) / T)
}

rows <- list(); controls <- list()
for (fig in truth$figures) {
  H <- fig$horizon; tk <- lapply(fig$arms, true_km)
  meanS <- sapply(names(tk), function(nm) { T <- min(H, tk[[nm]]$tmax); mean(step_at(tk[[nm]]$t, tk[[nm]]$s, seq(0, T, length.out = NG))) })
  ## scorer controls (never in denominators)
  for (nm in names(tk)) {
    ok <- score_curve(list(time = tk[[nm]]$t, surv = tk[[nm]]$s), tk[[nm]], H)
    sh <- score_curve(list(time = tk[[nm]]$t, surv = pmin(1, tk[[nm]]$s + 0.02)), tk[[nm]], H)
    controls[[length(controls) + 1]] <- data.frame(figure = fig$id, arm = nm, control = c("__control_true", "__control_shift002"),
      iae = c(ok$iae, sh$iae), accurate = c(ok$iae <= THR, sh$iae <= THR))
  }
  for (x in c("X1", "X2", "X3")) {
    cap <- caps[[fig$id]][[x]]
    arms <- if (isTRUE(cap$returned)) cap$arms else list()
    arms <- Filter(function(a) length(unlist(a$time)) > 0, arms)
    lab <- sapply(arms, function(a) label_role(x, a))
    resolved <- length(arms) == 2 && !any(is.na(lab)) && length(unique(lab)) == 2
    if (!resolved && length(arms) >= 1) {            # positional: upper curve <-> true arm with higher mean survival
      mS <- sapply(arms, function(a) { T <- min(H, max(sapply(tk, `[[`, "tmax"))); mean(step_at(a$time, a$surv, seq(0, T, length.out = NG))) })
      ordT <- names(sort(meanS, decreasing = TRUE)); lab <- rep(NA_character_, length(arms)); lab[order(-mS)][seq_len(min(2, length(arms)))] <- ordT[seq_len(min(2, length(arms)))]
    }
    for (nm in names(tk)) {
      j <- which(lab == nm)
      if (!length(j)) { rows[[length(rows) + 1]] <- data.frame(extractor = x, figure = fig$id, n = fig$n, cens = fig$cens, yaxis = fig$yaxis,
          marks = fig$marks, arm = nm, returned = FALSE, identity_resolved = FALSE, iae = NA, maxerr = NA, lm25 = NA, lm50 = NA, lm75 = NA,
          med_err = NA, accurate = FALSE, reason = if (!is.null(cap$reason)) cap$reason else if (isTRUE(cap$returned)) "arm missing" else "no figure returned"); next }
      sc <- score_curve(arms[[j[1]]], tk[[nm]], H)
      rows[[length(rows) + 1]] <- data.frame(extractor = x, figure = fig$id, n = fig$n, cens = fig$cens, yaxis = fig$yaxis, marks = fig$marks,
          arm = nm, returned = TRUE, identity_resolved = resolved, iae = sc$iae, maxerr = sc$maxerr, lm25 = sc$lm25, lm50 = sc$lm50,
          lm75 = sc$lm75, med_err = sc$med_err, accurate = sc$iae <= THR, reason = "")
    }
  }
}
cur <- do.call(rbind, rows); ctl <- do.call(rbind, controls)
dir.create("results", showWarnings = FALSE)
write.csv(cur, file.path("results", paste0("gate2", sfx, "-curves.csv")), row.names = FALSE)
write.csv(ctl, file.path("results", paste0("gate2", sfx, "-scorer-controls.csv")), row.names = FALSE)
nf <- length(truth$figures)
summ <- do.call(rbind, lapply(c("X1", "X2", "X3"), function(x) { d <- cur[cur$extractor == x, ]
  data.frame(extractor = x, figures_returned = sum(sapply(truth$figures, function(f) isTRUE(caps[[f$id]][[x]]$returned))), figures = nf,
    arms_returned = sum(d$returned), identity_resolved = sum(d$identity_resolved), accurate = sum(d$accurate), curves = nrow(d),
    median_iae = median(d$iae, na.rm = TRUE), max_iae = suppressWarnings(max(d$iae, na.rm = TRUE)),
    median_maxerr = median(d$maxerr, na.rm = TRUE)) }))
write.csv(summ, file.path("results", paste0("gate2", sfx, "-summary.csv")), row.names = FALSE)
strata <- aggregate(cbind(curves = 1, accurate = as.integer(accurate)) ~ extractor + n + cens + yaxis + marks, data = cur, FUN = sum)
write.csv(strata, file.path("results", paste0("gate2", sfx, "-strata.csv")), row.names = FALSE)
for (i in seq_len(nrow(summ))) with(summ[i, ], cat(sprintf("Gate 2%s %s: figures %d/%d, arms %d/%d, identity resolved %d/%d, accurate (IAE<=%.2f) %d/%d, median IAE %.4g\n",
  sfx, extractor, figures_returned, figures, arms_returned, curves, identity_resolved, curves, THR, accurate, curves, median_iae)))
ctl_ok <- all(ctl$accurate[ctl$control == "__control_true"]) && all(ctl$iae[ctl$control == "__control_true"] < 1e-3) && !any(ctl$accurate[ctl$control == "__control_shift002"])
cat(sprintf("Gate 2%s scorer controls: true curve accurate %d/%d (max IAE %.2g); +0.02 shift accurate %d/%d -> %s\n", sfx,
  sum(ctl$accurate[ctl$control == "__control_true"]), sum(ctl$control == "__control_true"), max(ctl$iae[ctl$control == "__control_true"]),
  sum(ctl$accurate[ctl$control == "__control_shift002"]), sum(ctl$control == "__control_shift002"), if (ctl_ok) "OK" else "FAILED"))
g2_counts <- list(controls_ok = ctl_ok)
for (i in seq_len(nrow(summ))) g2_counts[[summ$extractor[i]]] <- list(figures_returned = summ$figures_returned[i], arms_returned = summ$arms_returned[i],
  identity_resolved = summ$identity_resolved[i], accurate = summ$accurate[i], curves = summ$curves[i])
