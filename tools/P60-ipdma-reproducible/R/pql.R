# Reference penalised quasi-likelihood fit (PREREG 3.3), written independently of the page.
# Binomial GLMM with a random study intercept, common fixed effects, dispersion fixed at 1.
# Each PQL step: working response z and weights w from the current (beta, b); the working linear
# mixed model z = X beta + b_study + e, e ~ N(0, 1/w), is fitted by maximum likelihood: tau^2 solves
# the profile score equation (uniroot; beta profiled by GLS); b is the BLUP. Iterated to a change below `tol`.
pql_fit <- function(y, X, study, tol = 1e-11, maxit = 5000) {
  st <- as.integer(factor(study, levels = unique(study)))
  K <- max(st)
  idx <- split(seq_along(y), st)
  beta <- unname(coef(glm.fit(X, y, family = binomial())))
  b <- rep(0, K); tau2 <- 0.1
  work <- function(beta, b) {
    eta <- drop(X %*% beta) + b[st]; mu <- plogis(eta); w <- mu * (1 - mu)
    list(w = w, z = eta + (y - mu) / w)
  }
  # GLS pieces for one tau2 (Woodbury on each study block: V = diag(1/w) + tau2 * 11')
  gls <- function(t2, w, z) {
    p <- ncol(X); A <- matrix(0, p, p); r <- numeric(p); ld <- 0
    for (k in seq_len(K)) {
      i <- idx[[k]]; wk <- w[i]; Xk <- X[i, , drop = FALSE]; sw <- sum(wk); c <- t2 / (1 + t2 * sw)
      WX <- wk * Xk; sWX <- colSums(WX)
      A <- A + crossprod(Xk, WX) - c * tcrossprod(sWX)
      r <- r + crossprod(WX, z[i])[, 1] - c * sWX * sum(wk * z[i])
      ld <- ld + sum(-log(wk)) + log(1 + t2 * sw)
    }
    list(A = A, beta = drop(solve(A, r)), logdet = ld)
  }
  loglik <- function(t2, w, z) {
    g <- gls(t2, w, z); q <- 0
    for (k in seq_len(K)) {
      i <- idx[[k]]; wk <- w[i]; e <- z[i] - drop(X[i, , drop = FALSE] %*% g$beta)
      sw <- sum(wk); c <- t2 / (1 + t2 * sw); we <- wk * e
      q <- q + sum(we * e) - c * sum(we)^2
    }
    -0.5 * (g$logdet + q)
  }
  # analytic profile score for tau2 (envelope theorem; beta at its GLS value for this tau2)
  score_fn <- function(t2, w, z) {
    g <- gls(t2, w, z); sc <- 0
    for (k in seq_len(K)) {
      i <- idx[[k]]; wk <- w[i]; e <- z[i] - drop(X[i, , drop = FALSE] %*% g$beta); sw <- sum(wk)
      sc <- sc + 0.5 * (sum(wk * e)^2 / (1 + t2 * sw)^2 - sw / (1 + t2 * sw))
    }
    sc
  }
  it <- 0; conv <- FALSE
  repeat {
    it <- it + 1
    wz <- work(beta, b)
    s0 <- score_fn(0, wz$w, wz$z)
    if (s0 <= 0) t2n <- 0 else {
      hi <- 1; while (score_fn(hi, wz$w, wz$z) > 0) hi <- hi * 2
      t2n <- uniroot(function(t) score_fn(t, wz$w, wz$z), c(0, hi), tol = 1e-15, maxiter = 1000)$root
    }
    g <- gls(t2n, wz$w, wz$z)
    bn <- numeric(K)
    for (k in seq_len(K)) {
      i <- idx[[k]]; wk <- wz$w[i]; e <- wz$z[i] - drop(X[i, , drop = FALSE] %*% g$beta)
      bn[k] <- t2n * sum(wk * e) / (1 + t2n * sum(wk))
    }
    ch <- max(abs(c(g$beta - beta, bn - b, t2n - tau2)))
    beta <- g$beta; b <- bn; tau2 <- t2n
    if (ch < tol) { conv <- TRUE; break }
    if (it >= maxit) break
  }
  wz <- work(beta, b)
  V <- solve(gls(tau2, wz$w, wz$z)$A)
  score <- score_fn(tau2, wz$w, wz$z)
  list(beta = beta, se = sqrt(diag(V)), tau2 = tau2, b = b, iterations = it, converged = conv, score = score, at_bound = tau2 == 0)
}
