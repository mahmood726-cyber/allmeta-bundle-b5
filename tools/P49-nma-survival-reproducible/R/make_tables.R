# Paper tables from results/checks-*.csv:  Rscript --no-environ R/make_tables.R
source("R/common.R")
o <- read.csv("results/checks-original.csv"); f <- read.csv("results/checks-fixed.csv")
stopifnot(identical(paste(o$config, o$category, o$interval, o$treatment, o$quantity), paste(f$config, f$category, f$interval, f$treatment, f$quantity)))
o$case <- sub("\\|.*", "", o$config)
t1 <- aggregate(cbind(checks = 1, passed_original = as.integer(o$pass), passed_fixed = as.integer(f$pass)) ~ category, data = cbind(o, fp = f$pass), FUN = sum)
t1 <- rbind(t1, data.frame(category = "TOTAL", checks = sum(t1$checks), passed_original = sum(t1$passed_original), passed_fixed = sum(t1$passed_fixed)))
write.csv(t1, "results/table1.csv", row.names = FALSE)
fa <- aggregate(cbind(checks = 1, failed_original = as.integer(!o$pass)) ~ case, data = o, FUN = sum)
write.csv(fa, "results/failure_attribution_by_case.csv", row.names = FALSE)
num <- f[!is.na(f$relerr), ]
mx <- aggregate(relerr ~ category + quantity, data = num, FUN = max)
write.csv(mx, "results/max_relerr_fixed.csv", row.names = FALSE)
print(t1); print(fa); print(mx, digits = 3)
