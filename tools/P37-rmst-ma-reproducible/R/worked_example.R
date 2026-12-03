# Worked example (PREREG A1): Oncologist 2026 doi:10.1093/oncolo/oyag175 (CC BY 4.0), per-trial 12-month RMST differences
# (months) with 95% CI from Fig 4D (OS) and Fig 5D (PFS). SE = (hi - lo) / (2 qnorm(0.975)). tau* = 12 months.
#   Rscript work/R/worked_example.R work/worked_example/worked_example_extracted.csv work/out/worked_example.json
args <- commandArgs(TRUE)
if (dir.exists('Rlib')) .libPaths(c(normalizePath('Rlib'), .libPaths()))
source(file.path(dirname(sub('^--file=', '', grep('^--file=', commandArgs(FALSE), value = TRUE))), 'versions.R'))
check_versions(); cat('Version check PASS:', paste(names(REQUIRED), installed_versions(), collapse = ', '), '\n')
suppressPackageStartupMessages(library(jsonlite))
g17 <- function(x) sprintf('%.17g', x)
d <- read.csv(args[1], stringsAsFactors = FALSE, colClasses = c('character', 'character', 'character', 'numeric', 'numeric', 'numeric'))
stopifnot(nrow(d) == 12, all(d$ci_hi > d$ci_lo), all(table(d$outcome) == 6))
out <- lapply(c('OS', 'PFS'), function(o) {
  x <- d[d$outcome == o, ]
  se <- (x$ci_hi - x$ci_lo) / (2 * qnorm(0.975))
  list(id = paste0('WE-', o), dataset = 'oncolo/oyag175', horizon = '12 months', tau = '12', unit = 'months', k = nrow(x),
       trials = lapply(seq_len(nrow(x)), function(i) list(label = x$study[i], therapy = x$therapy[i], diff = g17(x$rmst_diff_12m[i]),
         se = g17(se[i]), ci_lo_published = g17(x$ci_lo[i]), ci_hi_published = g17(x$ci_hi[i]))))
})
write_json(out, args[2], auto_unbox = TRUE, pretty = TRUE)
cat(sprintf('WORKED EXAMPLE: %s\n', paste(vapply(out, function(o) paste0(o$id, ' k=', o$k), ''), collapse = '; ')))
