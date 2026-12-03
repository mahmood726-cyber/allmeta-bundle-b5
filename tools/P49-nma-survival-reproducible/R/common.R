# Shared settings: pinned versions asserted (fail closed). Run every script from the archive root.
if (nzchar(Sys.getenv("P49_RLIB"))) .libPaths(c(Sys.getenv("P49_RLIB"), .libPaths()))
PINS <- c(R = "4.6.0", netmeta = "3.7.0", meta = "8.5.0", survival = "3.8.6", jsonlite = "2.0.0")
check_versions <- function() {
  got <- c(R = paste(R.version$major, R.version$minor, sep = "."),
           sapply(names(PINS)[-1], function(p) tryCatch(as.character(packageVersion(p)), error = function(e) "MISSING")))
  bad <- names(PINS)[got[names(PINS)] != PINS]
  if (length(bad)) { cat("VERSION CHECK FAILED:", paste0(bad, " want ", PINS[bad], " got ", got[bad], collapse = "; "), "\n"); quit(status = 3) }
  invisible(got)
}
TOL <- 1e-9
relerr <- function(a, r) abs(a - r) / pmax(1, abs(r))
# JS Number.prototype.toFixed(d) on the R value; tie = within TOL*max(1,|v|) of a rounding boundary
fixed_str <- function(v, d) sprintf(paste0("%.", d, "f"), v)
is_tie <- function(v, d) { z <- abs(v) * 10^d; abs((z - floor(z)) - 0.5) < TOL * max(1, abs(v)) * 10^d }
Z975 <- 1.959963984540054
