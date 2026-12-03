# compare(capture, ref): one row per pre-registered check. Checks are generated from the R reference, so a configuration
# missing from the capture fails every check it should have produced.
compare <- function(cap, ref) {
  rows <- list()
  chk <- function(cfg, cat, iv, t, q, app, r, num = TRUE, tie = FALSE) {
    if (num) {
      a <- if (is.null(app) || !is.numeric(app)) NA_real_ else app
      e <- relerr(a, r); pass <- !is.na(e) && e <= TOL
      rows[[length(rows) + 1]] <<- data.frame(config = cfg, category = cat, interval = iv, treatment = t, quantity = q,
        app = format(a, digits = 17), R = format(r, digits = 17), relerr = e, pass = pass, tie = FALSE)
    } else {
      a <- if (is.null(app)) NA_character_ else paste(app, collapse = ",")
      pass <- !is.na(a) && identical(a, paste(r, collapse = ","))
      if (!pass && tie) pass <- TRUE
      rows[[length(rows) + 1]] <<- data.frame(config = cfg, category = cat, interval = iv, treatment = t, quantity = q,
        app = a, R = paste(r, collapse = ","), relerr = NA_real_, pass = pass, tie = tie)
    }
  }
  srt <- function(x) sort(unlist(x))
  for (cfg in names(ref)) {
    R <- ref[[cfg]]; C <- cap$configs[[cfg]]
    E <- if (!is.null(C)) C$engine$result else NULL
    blocks <- if (!is.null(C)) C$rendered$blocks else list()
    heads <- vapply(blocks, function(b) b$heading, "")
    find_block <- function(prefix) { i <- which(startsWith(heads, prefix)); if (length(i) == 1) blocks[[i]] else NULL }
    ivR <- names(R$intervals); fitted <- ivR[!sapply(R$intervals, function(x) isTRUE(x$refused))]
    chk(cfg, "structure", "", "", "intervals fitted", if (!is.null(E)) srt(names(E$intervals)) else NULL, sort(fitted), num = FALSE)
    for (iv in ivR) {
      r <- R$intervals[[iv]]; a <- E$intervals[[iv]]
      if (isTRUE(r$refused)) {
        warned <- !is.null(E) && any(startsWith(unlist(E$warnings), paste0("interval ", iv, ":")))
        chk(cfg, "refusal", iv, "", paste("refused:", r$reason), if (!is.null(E)) is.null(a) && warned else NULL, TRUE, num = FALSE)
        next
      }
      chk(cfg, "structure", iv, "", "reference", a$refTreat, r$ref, num = FALSE)
      chk(cfg, "structure", iv, "", "treatments", if (!is.null(a)) srt(names(a$effects)) else NULL, sort(names(r$effects)), num = FALSE)
      for (t in names(r$effects)) {
        chk(cfg, "interval effect", iv, t, "logHR", a$effects[[t]]$logHR, r$effects[[t]]$logHR)
        chk(cfg, "interval effect", iv, t, "SE", a$effects[[t]]$se, r$effects[[t]]$se)
      }
      if (R$model == "re") chk(cfg, "tau2", iv, "", "tau2", a$tau2, r$tau2)
      # rendered block
      tau2 <- if (R$model == "re") r$tau2 else 0
      head <- paste0("Interval ", iv, " — vs ", r$ref, if (tau2 != 0) paste0(" (τ²=", fixed_str(tau2, 4), ")") else "")
      b <- find_block(paste0("Interval ", iv, " — "))
      chk(cfg, "rendered", iv, "", "heading", if (!is.null(b)) b$heading else NULL, head, num = FALSE, tie = tau2 != 0 && is_tie(tau2, 4))
      rend_rows(chk, cfg, iv, b, r$effects)
    }
    chk(cfg, "structure", "pooled", "", "pooled treatments", if (!is.null(E)) srt(names(E$pooled)) else NULL, sort(names(R$pooled)), num = FALSE)
    for (t in names(R$pooled)) {
      chk(cfg, "pooled", "pooled", t, "logHR", E$pooled[[t]]$logHR, R$pooled[[t]]$logHR)
      chk(cfg, "pooled", "pooled", t, "SE", E$pooled[[t]]$se, R$pooled[[t]]$se)
    }
    b <- find_block("Pooled across intervals")
    if (length(R$pooled)) rend_rows(chk, cfg, "pooled", b, R$pooled)
    else chk(cfg, "rendered", "pooled", "", "no pooled table", if (!is.null(C)) is.null(b) else NULL, TRUE, num = FALSE)
  }
  do.call(rbind, rows)
}
rend_rows <- function(chk, cfg, iv, b, effects) {
  ts <- sort(names(effects))
  got <- if (!is.null(b)) b$rows else list()
  chk(cfg, "rendered", iv, "", "row treatments", if (!is.null(b)) sapply(got, function(x) x[[1]]) else NULL, ts, num = FALSE)
  for (t in ts) {
    e <- effects[[t]]; g <- Filter(function(x) identical(x[[1]], t), got); g <- if (length(g) == 1) unlist(g[[1]]) else NULL
    lo <- exp(e$logHR - Z975 * e$se); hi <- exp(e$logHR + Z975 * e$se); hr <- exp(e$logHR)
    want <- c(fixed_str(e$logHR, 4), fixed_str(e$se, 4), paste0(fixed_str(hr, 3), " (", fixed_str(lo, 3), ", ", fixed_str(hi, 3), ")"))
    ties <- c(is_tie(e$logHR, 4), is_tie(e$se, 4), is_tie(hr, 3) || is_tie(lo, 3) || is_tie(hi, 3))
    for (k in 1:3) chk(cfg, "rendered", iv, t, c("logHR 4dp", "SE 4dp", "HR (95% CI) 3dp")[k],
                       if (!is.null(g)) g[k + 1] else NULL, want[k], num = FALSE, tie = ties[k] && !is.null(g))
  }
}
