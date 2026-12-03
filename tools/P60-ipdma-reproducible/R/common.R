# Shared settings: lane-local library first (if present), pinned versions asserted (fail closed).
.libPaths(c(normalizePath(file.path("..", "Rlib"), mustWork = FALSE), .libPaths()))
if (nzchar(Sys.getenv("P60_RLIB"))) .libPaths(c(Sys.getenv("P60_RLIB"), .libPaths()))
PINS <- c(R = "4.6.0", metafor = "5.2.1", lme4 = "2.0.6", survival = "3.8.6", jsonlite = "2.0.0", Matrix = "1.7.5")
check_versions <- function() {
  got <- c(R = paste(R.version$major, R.version$minor, sep = "."),
           sapply(names(PINS)[-1], function(p) tryCatch(gsub("-", ".", as.character(packageVersion(p))), error = function(e) "MISSING")))
  bad <- names(PINS)[got[names(PINS)] != PINS]
  if (length(bad)) { cat("VERSION CHECK FAILED:", paste0(bad, " want ", PINS[bad], " got ", got[bad], collapse = "; "), "\n"); quit(status = 3) }
  invisible(got)
}
# Tolerance tiers (PREREG section 4): |app - R| <= tol * max(1, |R|)
TOL <- c(T1 = 1e-9, T2 = 1e-5, T3 = 1e-4)
within_tol <- function(app, ref, tier) {
  # a missing or non-finite app value is a failure; reference values are always finite (oracle self-check)
  !is.na(app) & is.finite(app) & is.finite(ref) & abs(app - ref) <= TOL[[tier]] * pmax(1, abs(ref))
}
