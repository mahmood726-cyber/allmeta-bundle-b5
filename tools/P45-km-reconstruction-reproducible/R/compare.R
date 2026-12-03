# compare(capture, ref, corpus) -> one row per check.  Quantities (PREREG section 3):
#  Q0 refusal agreement; Q1 N reconstructed; Q2 events; Q3 censored; Q4 sorted event times; Q5 sorted censoring times;
#  Q6 events per at-risk interval; Q7 censored per at-risk interval; Q8 page KM curve (on the page's own IPD) vs
#  survfit on the IPDfromKM IPD, as step functions on the union of jump times; Q9 page median vs survfit median;
#  Q10 page KM engine applied to the IPDfromKM IPD vs survfit; Q11 page median engine on the IPDfromKM IPD vs survfit.
#  K probes: Q10 and Q11 only.  Counts exact; times and survival within TOL relative to max(1, |reference|).
stepfun_at <- function(time, surv, at) {          # right-continuous KM step function, S = 1 before the first time
  time <- unlist(time); surv <- unlist(surv)
  if (!length(time)) return(rep(1, length(at)))
  i <- findInterval(at, time)
  ifelse(i == 0, 1, surv[pmax(i, 1)])
}
interval_counts <- function(time, status, cuts) {  # cuts = at-risk times; interval j = [cuts_j, cuts_{j+1})
  j <- findInterval(time, cuts); j[j == 0] <- 1
  c(events = list(tabulate(j[status == 1], length(cuts))), cens = list(tabulate(j[status == 0], length(cuts))))
}
med <- function(x) if (is.null(x)) NA_real_ else as.numeric(x)

compare <- function(cap, ref, corpus) {
  rows <- list()
  add <- function(id, family, q, pass, detail = "") rows[[length(rows) + 1]] <<- data.frame(config = id, family = family, quantity = q, pass = isTRUE(pass), detail = detail)
  for (cf in corpus$configs) {
    id <- cf$id; o <- ref$configs[[id]]; a <- cap$configs[[id]]
    if (is.null(a)) a <- list(refused = TRUE, error = "configuration missing from capture", missing = TRUE)
    add(id, cf$family, "Q0_refusal", isTRUE(o$refused) == isTRUE(a$refused) && is.null(a$missing),
        sprintf("oracle refused=%s app refused=%s %s", isTRUE(o$refused), isTRUE(a$refused), if (!is.null(a$error)) a$error else ""))
    if (isTRUE(o$refused)) next
    ok <- !isTRUE(a$refused)
    ot <- unlist(o$ipd_time); os <- unlist(o$ipd_status)
    at <- if (ok) unlist(a$ipd_time) else numeric(0); as <- if (ok) unlist(a$ipd_status) else integer(0)
    add(id, cf$family, "Q1_n", ok && length(at) == length(ot), sprintf("app %d ref %d", length(at), length(ot)))
    add(id, cf$family, "Q2_events", ok && sum(as == 1) == sum(os == 1), sprintf("app %d ref %d", sum(as == 1), sum(os == 1)))
    add(id, cf$family, "Q3_censored", ok && sum(as == 0) == sum(os == 0), sprintf("app %d ref %d", sum(as == 0), sum(os == 0)))
    ae <- sort(at[as == 1]); re <- sort(ot[os == 1]); ac <- sort(at[as == 0]); rc <- sort(ot[os == 0])
    dmax <- function(x, y) if (length(x) == length(y) && length(x)) sprintf("max|d|=%.3g", max(abs(x - y))) else sprintf("lengths %d vs %d", length(x), length(y))
    add(id, cf$family, "Q4_event_times", ok && near(ae, re), dmax(ae, re))
    add(id, cf$family, "Q5_censor_times", ok && near(ac, rc), dmax(ac, rc))
    cuts <- if (is.null(cf$trisk)) 0 else unlist(cf$trisk)
    ic_a <- interval_counts(at, as, cuts); ic_r <- interval_counts(ot, os, cuts)
    add(id, cf$family, "Q6_events_per_interval", ok && identical(ic_a$events, ic_r$events),
        sprintf("app [%s] ref [%s]", paste(ic_a$events, collapse = " "), paste(ic_r$events, collapse = " ")))
    add(id, cf$family, "Q7_censored_per_interval", ok && identical(ic_a$cens, ic_r$cens),
        sprintf("app [%s] ref [%s]", paste(ic_a$cens, collapse = " "), paste(ic_r$cens, collapse = " ")))
    grid <- sort(unique(c(0, unlist(o$km_time), if (ok) unlist(a$km_time))))
    sa <- if (ok) stepfun_at(a$km_time, a$km_surv, grid) else rep(NA_real_, length(grid))
    sr <- stepfun_at(o$km_time, o$km_surv, grid)
    add(id, cf$family, "Q8_km_curve", ok && near(sa, sr), if (ok) sprintf("max|dS|=%.3g on %d grid times", max(abs(sa - sr)), length(grid)) else "app refused")
    ma <- if (ok) med(a$km_median) else NA_real_; mr <- med(o$km_median)
    add(id, cf$family, "Q9_median", ok && near(ma, mr), sprintf("app %s ref %s", format(ma, digits = 10), format(mr, digits = 10)))
    ko <- a$km_on_oracle
    if (is.null(ko) || !is.null(ko$error)) {
      add(id, cf$family, "Q10_km_engine", FALSE, "not captured"); add(id, cf$family, "Q11_median_engine", FALSE, "not captured")
    } else {
      g2 <- sort(unique(c(0, unlist(o$km_time), unlist(ko$km_time))))
      s1 <- stepfun_at(ko$km_time, ko$km_surv, g2); s2 <- stepfun_at(o$km_time, o$km_surv, g2)
      add(id, cf$family, "Q10_km_engine", near(s1, s2), sprintf("max|dS|=%.3g", max(abs(s1 - s2))))
      add(id, cf$family, "Q11_median_engine", near(med(ko$median), mr), sprintf("app %s ref %s", format(med(ko$median), digits = 10), format(mr, digits = 10)))
    }
  }
  for (k in corpus$kprobes) {
    o <- ref$kprobes[[k$id]]; ko <- cap$kprobes[[k$id]]
    if (is.null(ko) || !is.null(ko$error)) { add(k$id, "K", "Q10_km_engine", FALSE, "not captured"); add(k$id, "K", "Q11_median_engine", FALSE, "not captured"); next }
    g2 <- sort(unique(c(0, unlist(o$km_time), unlist(ko$km_time))))
    s1 <- stepfun_at(ko$km_time, ko$km_surv, g2); s2 <- stepfun_at(o$km_time, o$km_surv, g2)
    add(k$id, "K", "Q10_km_engine", near(s1, s2), sprintf("max|dS|=%.3g", max(abs(s1 - s2))))
    add(k$id, "K", "Q11_median_engine", near(med(ko$median), med(o$km_median)), sprintf("app %s ref %s", format(med(ko$median), digits = 10), format(med(o$km_median), digits = 10)))
  }
  do.call(rbind, rows)
}
