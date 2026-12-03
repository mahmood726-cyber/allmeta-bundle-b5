# compare(capture, ref, corpus) -> one row per check (PREREG section 5)
num_or_na <- function(x) if (is.null(x)) NA_real_ else if (is.character(x)) suppressWarnings(as.numeric(x)) else as.numeric(x)
fmt_app <- function(x) if (is.null(x)) "null" else if (is.numeric(x)) sprintf("%.17g", x) else as.character(x)

# expected rendered string and tie flag for value r at d decimals
exp_str <- function(r, d, na_str, suffix = "", scale = 1) {
  if (!is.finite(r)) return(list(s = na_str, tie = FALSE))
  z <- r * scale * 10^d
  tie <- abs(abs(z - floor(z)) - 0.5) <= TOL * max(1, abs(z))
  list(s = paste0(sprintf(paste0("%.", d, "f"), r * scale), suffix), tie = tie)
}

zero_eq <- function(a, e) {              # PREREG A2: sign of a displayed zero ignored
  z <- function(x) sub("^-", "", x); grepl("^-?0([.]0+)?%?$", a) && grepl("^-?0([.]0+)?%?$", e) && identical(z(a), z(e))
}
compare <- function(cap, ref, corpus, A2 = TRUE) {
  rows <- list()
  add <- function(id, q, app, r, pass, tie = FALSE)
    rows[[length(rows) + 1]] <<- data.frame(config = id, group = grp[[id]], quantity = q, app = app, ref = r,
                                            pass = pass, tie = tie, stringsAsFactors = FALSE)
  grp <- setNames(lapply(corpus, `[[`, "group"), sapply(corpus, `[[`, "id"))
  for (id in names(ref)) {
    R <- ref[[id]]; C <- cap$configs[[id]]
    if (is.null(C)) { add(id, "configuration present", "missing", "present", FALSE); next }
    A <- C$result; D <- C$display
    if (!isTRUE(R$ok)) {
      add(id, "refusal (k < 3)", if (is.null(A) && !is.null(D$message) && grepl("Need", D$message)) "refused" else "not refused",
          "refused", is.null(A) && !is.null(D$message) && grepl("Need", D$message))
      next
    }
    if (is.null(A) || !isTRUE(A$ok)) { add(id, "ok", "no result", "result", FALSE); next }
    add(id, "k", fmt_app(A$k), as.character(R$k), identical(as.integer(A$k), as.integer(R$k)))
    for (q in c("slope", "intercept", "r2_naive", "pearson", "Q", "df", "i2", "r2_adj", "ste", "loo_min", "loo_max")) {
      a <- num_or_na(A[[q]]); r <- num_or_na(R[[q]])
      ok <- if (is.na(r)) is.null(A[[q]]) else (!is.null(A[[q]]) && is.finite(a) && close_enough(a, r))
      add(id, q, fmt_app(A[[q]]), if (is.na(r)) "NA" else sprintf("%.17g", r), ok)
    }
    add(id, "adj_degenerate", fmt_app(A$adj_degenerate), as.character(R$adj_degenerate), identical(isTRUE(A$adj_degenerate), isTRUE(R$adj_degenerate)) && is.logical(A$adj_degenerate))
    add(id, "adj_reason present iff degenerate", as.character(!is.null(A$adj_reason)), as.character(R$adj_degenerate), (!is.null(A$adj_reason)) == isTRUE(R$adj_degenerate))
    rl <- R$loo; al <- A$loo
    for (j in seq_along(rl)) {
      r <- num_or_na(rl[[j]]); aj <- if (j <= length(al)) al[[j]] else NULL
      a <- num_or_na(aj$r2)
      okl <- !is.null(aj) && identical(aj$left_out, R$labels[[j]])
      ok <- okl && (if (is.na(r)) is.null(aj$r2) else (!is.null(aj$r2) && is.finite(a) && close_enough(a, r)))
      add(id, sprintf("loo[%d]", j), if (is.null(aj)) "missing" else paste(aj$left_out, fmt_app(aj$r2)),
          paste(R$labels[[j]], if (is.na(r)) "NA" else sprintf("%.17g", r)), ok)
    }
    if (length(al) != length(rl)) add(id, "loo length", as.character(length(al)), as.character(length(rl)), FALSE)
    ## Q10 display
    st <- D$stats
    spec <- list(
      list(key = "Adjusted R²", e = exp_str(num_or_na(R$r2_adj), 2, "refused")),
      list(key = "Naive R²", e = exp_str(num_or_na(R$r2_naive), 2, EM_DASH)),
      list(key = "Pearson r", e = exp_str(num_or_na(R$pearson), 2, EM_DASH)),
      list(key = "I² (final)", e = exp_str(num_or_na(R$i2), 0, "NA", "%", 100)),
      list(key = "Slope", e = exp_str(num_or_na(R$slope), 3, EM_DASH)),
      list(key = "STE", e = exp_str(num_or_na(R$ste), 2, EM_DASH)))
    for (sp in spec) {
      a <- st[[sp$key]]; a <- if (is.null(a)) "missing" else a
      add(id, paste("display", sp$key), a, sp$e$s, sp$e$tie || identical(a, sp$e$s) || (A2 && zero_eq(a, sp$e$s)), sp$e$tie)
    }
    lo <- exp_str(num_or_na(R$loo_min), 2, EM_DASH); hi <- exp_str(num_or_na(R$loo_max), 2, EM_DASH)
    el <- if (is.finite(num_or_na(R$loo_min))) paste0(lo$s, EN_DASH, hi$s) else EM_DASH
    a <- if (is.null(D$loo)) "missing" else D$loo
    add(id, "display leave-one-out range", a, el, lo$tie || hi$tie || identical(a, el), lo$tie || hi$tie)
    ec <- if (isTRUE(R$adj_degenerate)) "bad" else if (num_or_na(R$r2_adj) >= 0.7) "ok" else "warn"
    add(id, "display verdict class", if (is.null(D$verdict_class)) "missing" else D$verdict_class, ec, identical(D$verdict_class, ec))
  }
  do.call(rbind, rows)
}

oracle_selfchecks <- function(ref) {
  rows <- list()
  for (id in names(ref)) for (nm in names(ref[[id]]$selfchecks)) {
    v <- num_or_na(unlist(ref[[id]]$selfchecks[[nm]]))
    rows[[length(rows) + 1]] <- data.frame(config = id, check = nm, a = v[1], b = v[2], pass = isTRUE(close_enough(v[1], v[2])))
  }
  do.call(rbind, rows)
}
