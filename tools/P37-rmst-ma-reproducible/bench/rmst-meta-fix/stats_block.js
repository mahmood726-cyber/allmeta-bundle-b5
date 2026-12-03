/* log-Gamma (Lanczos, g = 7, n = 9; relative error ~1e-15 for x > 0) */
function lnGamma(x) {
  var c = [0.99999999999980993, 676.5203681218851, -1259.1392167224028, 771.32342877765313, -176.61502916214059,
    12.507343278686905, -0.13857109526572012, 9.9843695780195716e-6, 1.5056327351493116e-7];
  if (x < 0.5) return Math.log(Math.PI / Math.abs(Math.sin(Math.PI * x))) - lnGamma(1 - x);
  x -= 1;
  var a = c[0], t = x + 7.5;
  for (var i = 1; i < 9; i++) a += c[i] / (x + i);
  return 0.5 * Math.log(2 * Math.PI) + (x + 0.5) * Math.log(t) - t + Math.log(a);
}

/* Regularized incomplete gamma P(a, x) and Q(a, x) (series / Lentz continued fraction; Numerical Recipes 6.2) */
function gammaPQ(a, x) {
  if (!(x > 0)) return { P: 0, Q: 1 };
  var gln = lnGamma(a), i;
  if (x < a + 1) {
    var ap = a, sum = 1 / a, del = sum;
    for (i = 0; i < 10000; i++) { ap += 1; del *= x / ap; sum += del; if (Math.abs(del) < Math.abs(sum) * 1e-17) break; }
    var P = sum * Math.exp(-x + a * Math.log(x) - gln);
    return { P: P, Q: 1 - P };
  }
  var FPMIN = 1e-300, b = x + 1 - a, c = 1 / FPMIN, d = 1 / b, h = d;
  for (i = 1; i < 10000; i++) {
    var an = -i * (i - a); b += 2;
    d = an * d + b; if (Math.abs(d) < FPMIN) d = FPMIN;
    c = b + an / c; if (Math.abs(c) < FPMIN) c = FPMIN;
    d = 1 / d; var dl = d * c; h *= dl;
    if (Math.abs(dl - 1) < 1e-16) break;
  }
  var Q = Math.exp(-x + a * Math.log(x) - gln) * h;
  return { P: 1 - Q, Q: Q };
}

/* Normal CDF via erfc(z) = Q(1/2, z^2): accurate to ~1e-15 relative (replaces Abramowitz & Stegun 26.2.17, error ~1e-7) */
function normalCDF(x) {
  if (!isFinite(x)) return x > 0 ? 1 : 0;
  var z = x / Math.SQRT2, tail = 0.5 * gammaPQ(0.5, z * z).Q; // tail = P(N > |x|)
  return x >= 0 ? 1 - tail : tail;
}

/* Normal quantile: Wichura (1988) AS 241 (PPND16), the algorithm of R's qnorm(); relative error ~1e-16
   (replaces Acklam's approximation, relative error ~1e-9) */
function normalQuantile(p) {
  if (p <= 0) return -Infinity;
  if (p >= 1) return Infinity;
  var q = p - 0.5, r, val;
  if (Math.abs(q) <= 0.425) {
    r = 0.180625 - q * q;
    return q * (((((((r * 2509.0809287301226727 + 33430.575583588128105) * r + 67265.770927008700853) * r +
      45921.953931549871457) * r + 13731.693765509461125) * r + 1971.5909503065514427) * r +
      133.14166789178437745) * r + 3.387132872796366608) /
      (((((((r * 5226.495278852545925 + 28729.085735721942674) * r + 39307.89580009271061) * r +
      21213.794301586595867) * r + 5394.1960214247511077) * r + 687.1870074920579083) * r +
      42.313330701600911252) * r + 1);
  }
  r = Math.sqrt(-Math.log(q < 0 ? p : 1 - p));
  if (r <= 5) {
    r -= 1.6;
    val = (((((((r * 7.7454501427834140764e-4 + 0.0227238449892691845833) * r + 0.24178072517745061177) * r +
      1.27045825245236838258) * r + 3.64784832476320460504) * r + 5.7694972214606914055) * r +
      4.6303378461565452959) * r + 1.42343711074968357734) /
      (((((((r * 1.05075007164441684324e-9 + 5.475938084995344946e-4) * r + 0.0151986665636164571966) * r +
      0.14810397642748007459) * r + 0.68976733498510000455) * r + 1.6763848301838038494) * r +
      2.05319162663775882187) * r + 1);
  } else {
    r -= 5;
    val = (((((((r * 2.01033439929228813265e-7 + 2.71155556874348757815e-5) * r + 0.0012426609473880784386) * r +
      0.026532189526576123093) * r + 0.29656057182850489123) * r + 1.7848265399172913358) * r +
      5.4637849111641143699) * r + 6.6579046435011037772) /
      (((((((r * 2.04426310338993978564e-15 + 1.4215117583164458887e-7) * r + 1.8463183175100546818e-5) * r +
      7.868691311456132591e-4) * r + 0.0148753612908506148525) * r + 0.13692988092273580531) * r +
      0.59983220655588793769) * r + 1);
  }
  return q < 0 ? -val : val;
}

/* Regularized incomplete beta I_x(a, b) (Lentz continued fraction; Numerical Recipes 6.4) */
function betaInc(a, b, x) {
  if (x <= 0) return 0;
  if (x >= 1) return 1;
  var bt = Math.exp(lnGamma(a + b) - lnGamma(a) - lnGamma(b) + a * Math.log(x) + b * Math.log(1 - x));
  function cf(a, b, x) {
    var FPMIN = 1e-300, qab = a + b, qap = a + 1, qam = a - 1, c = 1, d = 1 - qab * x / qap;
    if (Math.abs(d) < FPMIN) d = FPMIN; d = 1 / d; var h = d;
    for (var m = 1; m <= 10000; m++) {
      var m2 = 2 * m, aa = m * (b - m) * x / ((qam + m2) * (a + m2));
      d = 1 + aa * d; if (Math.abs(d) < FPMIN) d = FPMIN; c = 1 + aa / c; if (Math.abs(c) < FPMIN) c = FPMIN; d = 1 / d; h *= d * c;
      aa = -(a + m) * (qab + m) * x / ((a + m2) * (qap + m2));
      d = 1 + aa * d; if (Math.abs(d) < FPMIN) d = FPMIN; c = 1 + aa / c; if (Math.abs(c) < FPMIN) c = FPMIN; d = 1 / d;
      var del = d * c; h *= del; if (Math.abs(del - 1) < 1e-16) break;
    }
    return h;
  }
  return x < (a + 1) / (a + b + 2) ? bt * cf(a, b, x) / a : 1 - bt * cf(b, a, 1 - x) / b;
}

/* Student t CDF (exact, via the incomplete beta function) */
function tCDF(x, df) {
  if (!isFinite(x)) return x > 0 ? 1 : 0;
  var tail = 0.5 * betaInc(df / 2, 0.5, df / (df + x * x)); // P(T > |x|)
  return x >= 0 ? 1 - tail : tail;
}

/* Student t quantile: bisection on the exact CDF to machine precision (replaces a 4-decimal lookup table and a
   Cornish-Fisher expansion) */
function tQuantile(p, df) {
  if (!(df > 0)) return normalQuantile(p);
  if (p <= 0) return -Infinity;
  if (p >= 1) return Infinity;
  if (p === 0.5) return 0;
  if (p < 0.5) return -tQuantile(1 - p, df);
  var lo = 0, hi = 1;
  while (tCDF(hi, df) < p) { lo = hi; hi *= 2; }
  for (var i = 0; i < 200; i++) { var m = 0.5 * (lo + hi); if (m <= lo || m >= hi) break; if (tCDF(m, df) < p) lo = m; else hi = m; }
  return 0.5 * (lo + hi);
}

/* Upper-tail chi-squared probability P(X > x), exact (replaces the Wilson-Hilferty approximation) */
function chi2Upper(x, df) {
  if (!(df > 0)) return NaN;
  if (!(x > 0)) return 1;
  return gammaPQ(df / 2, x / 2).Q;
}
