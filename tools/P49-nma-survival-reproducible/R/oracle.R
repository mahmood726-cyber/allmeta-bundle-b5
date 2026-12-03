# R reference: netmeta per time interval on interval-specific log-HR contrasts (PREREG "Oracle").
#   Rscript --no-environ R/oracle.R      -> refs/oracle.json, results/oracle-selfchecks.csv
source("R/common.R"); check_versions()
suppressPackageStartupMessages({ library(netmeta); library(jsonlite) })
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
as_df <- function(rows) data.frame(study = sapply(rows, `[[`, "study"), treatment = sapply(rows, `[[`, "treatment"),
  interval = sapply(rows, `[[`, "interval"), events = sapply(rows, `[[`, "events"), ptime = sapply(rows, `[[`, "ptime"),
  stringsAsFactors = FALSE)
self <- list()
addself <- function(check, config, interval, value, tol, pass) self[[length(self) + 1]] <<-
  data.frame(check = check, config = config, interval = interval, value = value, tol = tol, pass = pass)

# S2: Poisson GLM per study x interval vs the pairwise() contrasts
s2_check <- function(pw, d, cc, cfg, iv) {
  worst <- 0
  for (s in unique(d$study)) {
    ds <- d[d$study == s, ]; ds <- ds[order(ds$treatment), ]
    ds$arm <- factor(ds$treatment, levels = ds$treatment)
    g <- suppressWarnings(glm(I(events + cc) ~ arm + offset(log(ptime)), family = poisson, data = ds,
                              control = glm.control(epsilon = 1e-15, maxit = 200)))
    b <- c(0, coef(g)[-1]); names(b) <- ds$treatment
    V <- matrix(0, nrow(ds), nrow(ds)); V[-1, -1] <- vcov(g)[-1, -1]; dimnames(V) <- list(ds$treatment, ds$treatment)
    vb <- vcov(g)[1, 1] # variance of the base log-rate
    for (k in which(pw$studlab == s)) {
      t1 <- pw$treat1[k]; t2 <- pw$treat2[k]
      te <- b[[t1]] - b[[t2]]
      ve <- function(t) if (t == ds$treatment[1]) 0 else V[t, t]
      se <- sqrt(ve(t1) + ve(t2) - 2 * (if (t1 != ds$treatment[1] && t2 != ds$treatment[1]) V[t1, t2] else 0))
      worst <- max(worst, relerr(pw$TE[k], te), relerr(pw$seTE[k], se))
    }
  }
  addself("S2 pairwise vs Poisson GLM", cfg, iv, worst, 1e-8, worst <= 1e-8)
}
# S3: explicit GLS with the arm-level Poisson covariance vs netmeta common effect
s3_check <- function(d, cc, nm, ref, cfg, iv) {
  trs <- sort(unique(d$treatment)); nonref <- setdiff(trs, ref)
  X <- NULL; y <- NULL; Vb <- list()
  for (s in unique(d$study)) {
    ds <- d[d$study == s, ]; ds <- ds[order(ds$treatment), ]
    lh <- log((ds$events + cc) / ds$ptime); v <- 1 / (ds$events + cc)
    m <- nrow(ds); Vs <- matrix(v[1], m - 1, m - 1); diag(Vs) <- v[-1] + v[1]; Vb[[length(Vb) + 1]] <- Vs
    for (a in 2:m) {
      x <- setNames(rep(0, length(nonref)), nonref)
      if (ds$treatment[a] != ref) x[ds$treatment[a]] <- 1
      if (ds$treatment[1] != ref) x[ds$treatment[1]] <- x[ds$treatment[1]] - 1
      X <- rbind(X, x); y <- c(y, lh[a] - lh[1])
    }
  }
  N <- length(y); V <- matrix(0, N, N); o <- 0
  for (B in Vb) { k <- nrow(B); V[o + seq_len(k), o + seq_len(k)] <- B; o <- o + k }
  W <- solve(V); C <- solve(t(X) %*% W %*% X); dhat <- drop(C %*% t(X) %*% W %*% y)
  worst <- max(relerr(nm$TE.common[nonref, ref], dhat), relerr(nm$seTE.common[nonref, ref], sqrt(diag(C))))
  addself("S3 netmeta common vs explicit GLS", cfg, iv, worst, TOL, worst <= TOL)
}

fit_core <- function(d, cc, cfg, iv) {
  ns <- table(d$study); d <- d[d$study %in% names(ns)[ns >= 2], ]
  if (!nrow(d)) return(NULL)                                     # no contrasts: interval not listed
  if (any(d$events + cc <= 0)) return(list(refused = TRUE, reason = "events + cc = 0"))
  ref <- sort(unique(d$treatment))[1]
  pw <- pairwise(treat = treatment, event = events, time = ptime, studlab = study, data = d,
                 sm = "IRR", incr = cc, method.incr = "all")
  if (netconnection(pw)$n.subnets > 1) return(list(refused = TRUE, reason = "disconnected"))
  nm <- suppressWarnings(netmeta(pw, common = TRUE, random = TRUE, method.tau = "DL", reference.group = ref))
  s2_check(pw, d, cc, cfg, iv); s3_check(d, cc, nm, ref, cfg, iv)
  list(refused = FALSE, ref = ref, nonref = setdiff(sort(unique(d$treatment)), ref), nm = nm)
}
extract <- function(core, model) {
  if (is.null(core) || core$refused) return(core)
  nm <- core$nm; ref <- core$ref
  re <- model == "re" && nm$df.Q > 0
  TE <- if (re) nm$TE.random else nm$TE.common; SE <- if (re) nm$seTE.random else nm$seTE.common
  eff <- setNames(lapply(core$nonref, function(t) list(logHR = TE[t, ref], se = SE[t, ref])), core$nonref)
  list(refused = FALSE, ref = ref, effects = eff, tau2 = if (model == "re") (if (re) nm$tau2 else 0) else NULL, df = nm$df.Q)
}

out <- list()
for (cs in corpus$cases) {
  d0 <- as_df(cs$rows); gref <- sort(unique(d0$treatment))[1]; ivs <- sort(unique(d0$interval))
  for (cc in unlist(cs$cc)) {
    cores <- list()
    for (iv in ivs) { r <- fit_core(d0[d0$interval == iv, ], cc, paste(cs$id, format(cc), sep = "|"), iv); if (!is.null(r)) cores[[iv]] <- r }
    for (model in unlist(cs$models)) {
      cfg <- paste(cs$id, model, format(cc), sep = "|")
      res <- lapply(cores, extract, model = model)
      pool <- list()
      for (iv in names(res)) { r <- res[[iv]]; if (r$refused || r$ref != gref) next
        for (t in names(r$effects)) { w <- 1 / r$effects[[t]]$se^2
          if (is.null(pool[[t]])) pool[[t]] <- c(sw = 0, swy = 0)
          pool[[t]] <- pool[[t]] + c(w, w * r$effects[[t]]$logHR) } }
      pooled <- lapply(pool, function(p) list(logHR = p[["swy"]] / p[["sw"]], se = sqrt(1 / p[["sw"]])))
      out[[cfg]] <- list(case = cs$id, model = model, cc = cc, globalRef = gref, intervals = res, pooled = pooled)
    }
  }
  cat(cs$id, "done
")
}
dir.create("refs", showWarnings = FALSE); dir.create("results", showWarnings = FALSE)
writeLines(toJSON(out, auto_unbox = TRUE, digits = NA, pretty = TRUE, null = "null"), "refs/oracle.json")
self <- do.call(rbind, self); write.csv(self, "results/oracle-selfchecks.csv", row.names = FALSE)
cat(sprintf("oracle: %d configurations; self-checks S2/S3 %d/%d\n", length(out), sum(self$pass), nrow(self)))
