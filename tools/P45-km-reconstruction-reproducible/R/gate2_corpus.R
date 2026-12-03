# Gate 2 corpus: 24 synthetic two-arm KM figures rendered from known IPD (vector PDF + 150-dpi PNG).
# Writes gate2/figures/<id>.pdf, <id>.png and gate2/truth.json (true IPD per arm, tick pixel positions for the PNG).
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite); library(survival) })
RNGkind("Mersenne-Twister", "Inversion", "Rejection")
VARIANT <- if (length(commandArgs(TRUE))) commandArgs(TRUE)[1] else ""     # "close" = amendment A2 (post hoc)
SFX <- if (nzchar(VARIANT)) paste0("_", VARIANT) else ""
FIGDIR <- file.path("gate2", paste0("figures", SFX))
dir.create(FIGDIR, recursive = TRUE, showWarnings = FALSE)
COL <- c(Control = "blue3", Experimental = "red3")
H <- 36; STEP <- 6

grid <- expand.grid(n = c(60, 200, 500), cens = c("admin", "heavy"), yaxis = c("prop", "percent"), marks = c("none", "marks"),
                    stringsAsFactors = FALSE)
sim_arm <- function(n, scale, cens) {
  et <- rweibull(n, 1.1, scale)
  ct <- if (cens == "heavy") runif(n, 0, 50) else rep(Inf, n)
  ct <- pmin(ct, H)
  data.frame(time = round(pmin(et, ct), 3), status = as.integer(et <= ct))
}
draw <- function(arms, yaxis, marks, legend_inside) {
  ys <- if (yaxis == "percent") 100 else 1
  par(mar = c(9, 8, 2, 2), las = 1, mgp = c(3, 0.8, 0))
  plot(NA, xlim = c(0, H), ylim = c(0, ys), xaxs = "i", yaxs = "i", axes = FALSE, xlab = "", ylab = "")
  at_x <- seq(0, H, by = STEP); at_y <- seq(0, ys, length.out = 6)
  if (VARIANT == "close") axis(1, at = at_x, mgp = c(3, 0.2, 0), tcl = -0.2) else axis(1, at = at_x); axis(2, at = at_y, labels = if (ys == 1) sprintf("%.1f", at_y) else sprintf("%d", round(at_y)))
  mtext("Months since randomisation", side = 1, line = 2.2); mtext(if (ys == 1) "Survival probability" else "Survival (%)", side = 2, line = 4.5, las = 0)
  for (nm in names(arms)) {
    a <- arms[[nm]]; f <- survfit(Surv(time, status) ~ 1, data = a)
    tt <- c(0, f$time, max(a$time)); ss <- c(1, f$surv, tail(f$surv, 1))
    lines(tt, ys * ss, type = "s", col = COL[[nm]], lwd = 1.5)
    if (marks == "marks") { ct <- a$time[a$status == 0 & a$time < H]
      if (length(ct)) points(ct, ys * stepfun(f$time, c(1, f$surv))(ct), pch = 3, cex = 0.5, col = COL[[nm]]) }
  }
  if (legend_inside) legend("topright", legend = names(COL), col = COL, lty = 1, lwd = 1.5, bty = "n")
  else { par(xpd = NA); legend(x = H * 0.30, y = ys * 1.07, legend = names(COL), col = COL, lty = 1, lwd = 1.5, bty = "n", horiz = TRUE); par(xpd = FALSE) }
  mtext("Number at risk", side = 1, line = 4, adj = 0, at = -H * 0.24, cex = 0.8)
  for (k in seq_along(arms)) {
    a <- arms[[k]]; mtext(names(arms)[k], side = 1, line = 4 + k, adj = 0, at = -H * 0.24, cex = 0.8)
    mtext(sapply(at_x, function(u) sum(a$time >= u)), side = 1, line = 4 + k, at = at_x, cex = 0.8)
  }
  list(at_x = at_x, at_y = at_y)
}

truth <- list()
for (i in seq_len(nrow(grid))) {
  g <- grid[i, ]; id <- sprintf("F%02d_n%d_%s_%s_%s", i, g$n, g$cens, g$yaxis, g$marks)
  set.seed(46000 + i)
  arms <- list(Control = sim_arm(g$n, 20, g$cens), Experimental = sim_arm(g$n, 30, g$cens))
  pdf(file.path(FIGDIR, paste0(id, ".pdf")), width = 7, height = 5.5, useDingbats = FALSE)
  draw(arms, g$yaxis, g$marks, legend_inside = TRUE); dev.off()
  png(file.path(FIGDIR, paste0(id, ".png")), width = 7, height = 5.5, units = "in", res = 150, type = "cairo")
  ax <- draw(arms, g$yaxis, g$marks, legend_inside = FALSE)
  px <- grconvertX(ax$at_x, "user", "device"); py <- grconvertY(ax$at_y, "user", "device")
  dev_w <- grconvertX(1, "ndc", "device"); dev_top <- grconvertY(1, "ndc", "device"); dev.off()
  truth[[id]] <- list(id = id, n = g$n, cens = g$cens, yaxis = g$yaxis, marks = g$marks, horizon = H,
    x_refs = lapply(seq_along(px), function(k) c(px[k], ax$at_x[k])), y_refs = lapply(seq_along(py), function(k) c(py[k], ax$at_y[k])),
    device = list(width = dev_w, top = dev_top),
    arms = lapply(arms, function(a) list(time = a$time, status = a$status)))
}
writeLines(toJSON(list(figures = unname(truth), colours = as.list(COL), png = list(res = 150, type = "cairo")), auto_unbox = TRUE, digits = NA), file.path("gate2", paste0("truth", SFX, ".json")))
cat(sprintf("gate2 corpus%s: %d figures (%d curves)
", SFX, length(truth), 2 * length(truth)))
