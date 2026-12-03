# Build the fixed rmst-meta page from the original (rmst-meta master d2f70cc) by explicit, asserted replacements.
#   python make_fix.py <original rmst-meta.html> <stats_block.js> <out rmst-meta.html>
import sys
src, blkf, out = sys.argv[1:4]
s = open(src, encoding='utf8').read()
blk = open(blkf, encoding='utf8').read()


def rep(old, new, count=1):
    global s
    n = s.count(old)
    assert n == count, (old[:70], n)
    s = s.replace(old, new)


# 1. accurate distribution functions (normal CDF/quantile, t CDF/quantile, chi-squared tail)
i = s.index('/* Normal CDF (Abramowitz & Stegun 26.2.17) */'); j = s.index('/* ---------- DerSimonian-Laird meta-analysis ---------- */')
s = s[:i] + blk + '\n' + s[j:]
i = s.index('/* Chi-squared CDF via regularized gamma (Wilson-Hilferty) */'); j = s.index('/* ---------- REML meta-analysis')
s = s[:i] + s[j:]
rep('pQ: 1 - chi2CDF(Q, k - 1),', 'pQ: chi2Upper(Q, k - 1),', 2)
# 2. prediction interval: t(0.975, k - 1), k >= 2 (Cochrane Handbook v6.5; the convention of allmeta shared/ma-core.js)
for c in ('  // Prediction interval (requires k >= 3)\n', '  // Prediction interval (k >= 3)\n'):
    rep(c + '  var pi = null;\n  if (k >= 3) {\n    var tVal = tQuantile(0.975, k - 2);',
        '  // Prediction interval: t(0.975, k - 1) (Cochrane Handbook v6.5), k >= 2\n  var pi = null;\n  if (k >= 2) {\n    var tVal = tQuantile(0.975, k - 1);')
# 3. REML: convergence to near machine precision; tau2-based I2 as metafor reports for REML
rep('  var maxIter = 100;', '  var maxIter = 1000;')
rep('    if (Math.abs(tau2New - tau2) < 1e-8) {', '    if (Math.abs(tau2New - tau2) <= 1e-13 * Math.max(1, tau2)) {')
rep('''  var ci = [muRE - z975 * seRE, muRE + z975 * seRE];
  var I2 = k > 1 ? Math.max(0, (Q - (k - 1)) / Q) * 100 : 0;

  // Prediction interval: t(0.975, k - 1) (Cochrane Handbook v6.5), k >= 2
  var pi = null;
  if (k >= 2) {
    var tVal = tQuantile(0.975, k - 1);
    var piHalf = tVal * Math.sqrt(tau2 + seRE * seRE);
    pi = [muRE - piHalf, muRE + piHalf];
  }

  // HKSJ adjustment (k >= 2)''', '''  var ci = [muRE - z975 * seRE, muRE + z975 * seRE];
  // I2 for REML is tau2-based (as metafor reports it): 100 tau2 / (tau2 + s2), s2 the typical within-study variance
  var s2 = (k - 1) * sumWFE / (sumWFE * sumWFE - sumW2FE);
  var I2 = (tau2 + s2) > 0 ? 100 * tau2 / (tau2 + s2) : 0;

  // Prediction interval: t(0.975, k - 1) (Cochrane Handbook v6.5), k >= 2
  var pi = null;
  if (k >= 2) {
    var tVal = tQuantile(0.975, k - 1);
    var piHalf = tVal * Math.sqrt(tau2 + seRE * seRE);
    pi = [muRE - piHalf, muRE + piHalf];
  }

  // HKSJ adjustment (k >= 2)''')
# 4. a common horizon is required; refusals clear the previous result
rep('''  var diffs = studies.map(function(s) { return s.diff; });
  var ses = studies.map(function(s) { return s.seDiff; });

  var dl = dlMeta(diffs, ses);''', '''  // RMST differences are comparable only at a common horizon: refuse to pool rows with different tau*
  var horizons = [];
  studies.forEach(function(s) { if (s.tau != null && horizons.indexOf(s.tau) < 0) horizons.push(s.tau); });
  if (horizons.length > 1) {
    lastResults = null;
    errDiv.innerHTML = '<div class="alert alert-warn">Studies have different time horizons (tau* = ' + horizons.sort(function(a, b) { return a - b; }).join(', ') +
      '). RMST differences are only comparable at a common horizon; analyse each horizon separately.</div>';
    return;
  }

  var diffs = studies.map(function(s) { return s.diff; });
  var ses = studies.map(function(s) { return s.seDiff; });

  var dl = dlMeta(diffs, ses);''')
rep('''    errDiv.innerHTML = '<div class="alert alert-warn">Need at least 2 valid studies to run meta-analysis.</div>';
    return;''', '''    lastResults = null;
    errDiv.innerHTML = '<div class="alert alert-warn">Need at least 2 valid studies to run meta-analysis.</div>';
    return;''')
# 5. strict numeric fields on CSV import (parseFloat read '1.2abc' as 1.2 and '0.4e' as 0.4)
rep('''  for (var i = startIdx; i < lines.length; i++) {
    var cols = lines[i].split(/[,\\t]/).map(function(c) { return c.trim(); });''', '''  // a field must be a complete number: parseFloat would read '1.2abc' as 1.2
  var strictNum = function(c) { return /^[-+]?(\\d+\\.?\\d*|\\.\\d+)([eE][-+]?\\d+)?$/.test(c) ? Number(c) : NaN; };
  for (var i = startIdx; i < lines.length; i++) {
    var cols = lines[i].split(/[,\\t]/).map(function(c) { return c.trim(); });''')
rep("addStudyRow({ name: cols[0] || '', rmst1: parseFloat(cols[1]), se1: parseFloat(cols[2]), rmst2: parseFloat(cols[3]), se2: parseFloat(cols[4]), tau: parseFloat(cols[5]) });",
    "addStudyRow({ name: cols[0] || '', rmst1: strictNum(cols[1]), se1: strictNum(cols[2]), rmst2: strictNum(cols[3]), se2: strictNum(cols[4]), tau: strictNum(cols[5]) });")
rep("addStudyRow({ name: cols[0] || '', diff: parseFloat(cols[1]), seDiff: parseFloat(cols[2]), tau: parseFloat(cols[3]) });",
    "addStudyRow({ name: cols[0] || '', diff: strictNum(cols[1]), seDiff: strictNum(cols[2]), tau: strictNum(cols[3]) });")
# 6. Methods text follows the computation
rep("""    'A 95% prediction interval was ' +
    'calculated (k &ge; 3).""", """    'A 95% prediction interval was ' +
    'calculated with a t distribution on k &minus; 1 degrees of freedom (Cochrane Handbook v6.5).""")
open(out, 'w', encoding='utf8', newline='').write(s)
print('fixed page written:', out)
