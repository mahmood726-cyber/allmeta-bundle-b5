# Shared settings: lane-local library first, pinned versions asserted (fail closed).
.libPaths(c(normalizePath(file.path("..", "Rlib"), mustWork = FALSE), .libPaths()))
if (nzchar(Sys.getenv("P52_RLIB"))) .libPaths(c(Sys.getenv("P52_RLIB"), .libPaths()))
PINS <- c(R = "4.6.0", metafor = "5.2.1", Surrogate = "3.4.3", jsonlite = "2.0.0", survival = "3.8.6")
check_versions <- function() {
  got <- c(R = paste(R.version$major, R.version$minor, sep = "."),
           sapply(names(PINS)[-1], function(p) tryCatch(as.character(packageVersion(p)), error = function(e) "MISSING")))
  bad <- names(PINS)[got[names(PINS)] != PINS]
  if (length(bad)) { cat("VERSION CHECK FAILED:", paste0(bad, " want ", PINS[bad], " got ", got[bad], collapse = "; "), "\n"); quit(status = 3) }
  invisible(got)
}
TOL <- 1e-9
close_enough <- function(a, r) abs(a - r) <= TOL * max(1, abs(r))
EM_DASH <- "\u2014"; EN_DASH <- "\u2013"
