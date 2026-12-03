# Exact versions required by every R step; any difference refuses the run (fail-closed).
REQUIRED <- c(R = '4.6.0', metafor = '5.2.1', survRM2 = '1.0.4', survival = '3.8.6', metadat = '1.6.0', jsonlite = '2.0.0')
installed_versions <- function(pkgs = names(REQUIRED)[-1])
  c(R = as.character(getRversion()), vapply(pkgs, function(p) tryCatch(as.character(packageVersion(p)), error = function(e) 'MISSING'), ''))
check_versions <- function(actual = installed_versions(), expected = REQUIRED) {
  if (!identical(actual, expected)) stop('Wrong R/package versions. Required: ', paste(names(expected), expected, collapse = ', '),
    '. Found: ', paste(names(actual), actual, collapse = ', '), call. = FALSE)
  invisible(TRUE)
}
