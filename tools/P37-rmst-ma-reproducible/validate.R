# One-command validation of the paper-37 RMST meta-analysis archive:  Rscript validate.R   (from the archive root)
# 1. refuses unless R and package versions equal R/versions.R (R 4.6.0, metafor 5.2.1, survRM2 1.0.4, survival 3.8.6,
#    metadat 1.6.0, jsonlite 2.0.0);
# 2. SHA-256 checks the complete inventory (SOURCE_SHA256.json);
# 3. rebuilds the corpus from the survival/survRM2 data (R/build_corpus.R) and the worked-example inputs
#    (R/worked_example.R) in .validate-work/, regenerates the page inputs and fit sets (bench/make_inputs.cjs) and requires
#    all of them to equal the archived data/ files;
# 4. refits every fit set with metafor (R/reference.R; no archived fit is reused) and requires the fresh reference to equal
#    results/reference.json within 1e-12 (normalised);
# 5. runs the gate (bench/compare.cjs, Node) on the ARCHIVED page captures against the FRESH reference: original pages and
#    fixed pages, plus planted defects D1-D3 on the fixed capture (each must fail), and requires every count to equal
#    expected/paper_values.json. Any failure stops with a nonzero exit.
# Set R_ENVIRON_USER to an empty file (NUL on Windows); set R_LIBS/R_LIBS_USER to libraries holding the exact versions;
# NODE to a Node.js >= 18 executable if `node` is not on PATH. No package is installed and no network access is needed.
start <- proc.time()[['elapsed']]
options(warn = 1)
source('R/versions.R')
cat('.libPaths():\n'); print(.libPaths()); cat(R.version.string, '\n')
actual <- installed_versions(); print(actual); check_versions(actual); cat('Version check PASS\n')
pins <- jsonlite::fromJSON('SOURCE_SHA256.json', simplifyVector = FALSE)
files <- list.files('.', recursive = TRUE, all.files = TRUE, no.. = TRUE)
files <- files[!grepl('^(\\.git|\\.validate-work)/', files) & !(files %in% c('SOURCE_SHA256.json'))]
if (anyDuplicated(names(pins)) || !setequal(files, names(pins)))
  stop('Inventory mismatch: missing ', paste(head(setdiff(names(pins), files), 3), collapse = ', '), '; extra ', paste(head(setdiff(files, names(pins)), 3), collapse = ', '))
h <- tools::sha256sum(names(pins)); bad <- names(pins)[unname(h) != unlist(pins, use.names = FALSE)]
if (length(bad)) stop('SHA-256 mismatch: ', paste(head(bad, 5), collapse = ', '))
cat(sprintf('Inventory SHA-256 PASS: %d files\n', length(pins)))
W <- '.validate-work'
if (file.exists(W)) stop('Existing .validate-work refused (stale-result guard); move it aside first')
dir.create(W)
rscript <- file.path(R.home('bin'), 'Rscript')
run_r <- function(...) { st <- system2(rscript, c('--no-environ', ...)); if (!identical(as.integer(st), 0L)) stop('R step failed: ', paste(..., collapse = ' ')) }
# 3. corpus rebuild
run_r('R/build_corpus.R', W)
run_r('R/worked_example.R', 'data/worked_example_extracted.csv', file.path(W, 'worked_example.json'))
same_json <- function(a, b, what) {
  A <- jsonlite::fromJSON(a, simplifyVector = FALSE); B <- jsonlite::fromJSON(b, simplifyVector = FALSE)
  if (!identical(A, B)) stop(what, ': fresh rebuild differs from the archived file')
  cat(what, 'rebuilt identically PASS\n')
}
same_json(file.path(W, 'corpus.json'), 'data/corpus.json', 'data/corpus.json')
same_json(file.path(W, 'worked_example.json'), 'data/worked_example.json', 'data/worked_example.json')
node <- Sys.getenv('NODE', unset = 'node')
W2 <- file.path(W, 'inputs'); dir.create(W2)
st <- system2(node, c('bench/make_inputs.cjs', file.path(W, 'corpus.json'), W2))
if (!identical(as.integer(st), 0L)) stop('make_inputs failed')
for (f in c('fitsets.json', 'configs.json', 'inputs_a.json', 'inputs_b.json')) same_json(file.path(W2, f), file.path('data', f), paste0('data/', f))
# 4. fresh metafor reference
run_r('R/reference.R', 'data/fitsets.json', file.path(W, 'reference.json'))
FR <- jsonlite::fromJSON(file.path(W, 'reference.json'), simplifyVector = FALSE)$reference
AR <- jsonlite::fromJSON('results/reference.json', simplifyVector = FALSE)$reference
flat <- function(x, p = '') if (is.list(x)) unlist(Map(function(v, n) flat(v, paste0(p, '/', n)), x, if (is.null(names(x))) seq_along(x) else names(x)), recursive = TRUE) else setNames(as.character(x), p)
fa <- flat(FR); aa <- flat(AR)
if (!identical(names(fa), names(aa))) stop('fresh reference structure differs from results/reference.json')
num <- suppressWarnings(as.numeric(fa)); numa <- suppressWarnings(as.numeric(aa)); isn <- !is.na(num) & !is.na(numa)
if (any(fa[!isn] != aa[!isn])) stop('fresh reference non-numeric fields differ')
dmax <- max(abs(num[isn] - numa[isn]) / pmax(1, abs(numa[isn])))
if (dmax > 1e-12) stop(sprintf('fresh reference differs from archived reference: max normalised difference %.3g', dmax))
cat(sprintf('Fresh metafor reference vs archived: %d numeric fields, max normalised difference %.3g PASS\n', sum(isn), dmax))
# 5. gate on archived captures against the fresh reference
for (f in c('configs.json', 'fitsets.json', 'corpus.json')) file.copy(file.path('data', f), W)
expected <- jsonlite::fromJSON('expected/paper_values.json', simplifyVector = FALSE)
gate <- function(tag, capA, capB, plant = NULL) {
  rep <- file.path(W, paste0('report_', tag, '.json'))
  out <- suppressWarnings(system2(node, c('bench/compare.cjs', W, capA, capB, rep, plant), stdout = TRUE, stderr = TRUE))
  st <- attr(out, 'status'); st <- if (is.null(st)) 0L else as.integer(st)
  lines <- grep('checks pass|GATE', out, value = TRUE); cat(paste0('[', tag, '] ', lines), sep = '\n')
  list(status = st, lines = lines)
}
check <- function(tag, got) {
  e <- expected$gate[[tag]]
  if (is.null(e)) stop('no expected values for ', tag)
  if (!identical(got$status, as.integer(e$exit_status)) || !identical(got$lines, unlist(e$lines)))
    stop(tag, ': gate output differs from expected/paper_values.json')
  cat(tag, 'matches expected/paper_values.json\n')
}
check('original', gate('original', 'results/capture_a_original.json', 'results/capture_b_original.json'))
check('fixed', gate('fixed', 'results/capture_a_fixed.json', 'results/capture_b_fixed.json'))
for (p in c('perturb', 'drop', 'string')) {
  g <- gate(paste0('plant_', p), 'results/capture_a_fixed.json', 'results/capture_b_fixed.json', paste0('--plant=', p))
  if (g$status == 0L) stop('planted defect ', p, ' was NOT rejected')
  check(paste0('plant_', p), g)
}
cat(sprintf('Runtime: %.1f seconds\n', proc.time()[['elapsed']] - start))
cat('VALIDATE PASS\n')
