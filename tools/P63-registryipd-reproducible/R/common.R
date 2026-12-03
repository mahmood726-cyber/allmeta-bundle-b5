# Shared settings: lane-local library first, pinned versions asserted (fail closed).
.libPaths(c(normalizePath(file.path("..", "Rlib"), mustWork = FALSE), .libPaths()))
if (nzchar(Sys.getenv("P63_RLIB"))) .libPaths(c(Sys.getenv("P63_RLIB"), .libPaths()))
PINS <- c(R = "4.6.0", survival = "3.8.6", IPDfromKM = "0.1.10", quadprog = "1.5.8", KMsurv = "0.1.6",
          asaur = "0.50", boot = "1.3.32", jsonlite = "2.0.0")
check_versions <- function() {
  got <- c(R = paste(R.version$major, R.version$minor, sep = "."),
           sapply(names(PINS)[-1], function(p) tryCatch(as.character(packageVersion(p)), error = function(e) "MISSING")))
  bad <- names(PINS)[got[names(PINS)] != PINS]
  if (length(bad)) { cat("VERSION CHECK FAILED:", paste0(bad, " want ", PINS[bad], " got ", got[bad], collapse = "; "), "\n"); quit(status = 3) }
  invisible(got)
}
TOL <- 1e-9                                   # relative to max(1, |reference|)
TOL_COX <- 1e-7                               # absolute, on the log hazard ratio (iterative fits; PREREG)
TOL_QP <- 1e-8                                # relative to max(1, |c|), closed form vs solve.QP
near <- function(a, r, tol = TOL) length(a) == length(r) && all(is.na(a) == is.na(r)) &&
  all(abs(a[!is.na(r)] - r[!is.na(r)]) <= tol * pmax(1, abs(r[!is.na(r)])))
nz <- function(x) if (is.null(x)) NA_real_ else as.numeric(x)
