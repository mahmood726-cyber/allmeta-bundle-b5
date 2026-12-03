# Shared settings: lane-local library first, pinned versions asserted (fail closed).
.libPaths(c(normalizePath(file.path("..", "Rlib"), mustWork = FALSE), .libPaths()))
if (nzchar(Sys.getenv("P45_RLIB"))) .libPaths(c(Sys.getenv("P45_RLIB"), .libPaths()))
PINS <- c(R = "4.6.0", IPDfromKM = "0.1.10", survival = "3.8.6", jsonlite = "2.0.0", dplyr = "1.2.1")
check_versions <- function() {
  got <- c(R = paste(R.version$major, R.version$minor, sep = "."),
           sapply(names(PINS)[-1], function(p) tryCatch(as.character(packageVersion(p)), error = function(e) "MISSING")))
  bad <- names(PINS)[got[names(PINS)] != PINS]
  if (length(bad)) { cat("VERSION CHECK FAILED:", paste0(bad, " want ", PINS[bad], " got ", got[bad], collapse = "; "), "\n"); quit(status = 3) }
  invisible(got)
}
TOL <- 1e-9                                   # relative to max(1, |reference|)
near <- function(a, r) length(a) == length(r) && all(is.na(a) == is.na(r)) &&
  all(abs(a[!is.na(r)] - r[!is.na(r)]) <= TOL * pmax(1, abs(r[!is.na(r)])))
num15 <- function(x) sprintf("%.15g", x)      # round-trips the doubles used here
parse_pairs <- function(txt) {                 # the same numbers the page parses
  rows <- strsplit(strsplit(txt, "\n", fixed = TRUE)[[1]], "[, ]+")
  m <- t(sapply(rows, function(r) as.numeric(r[nzchar(r)][1:2])))
  data.frame(a = m[, 1], b = m[, 2])
}
