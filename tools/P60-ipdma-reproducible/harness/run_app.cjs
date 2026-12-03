'use strict';
// node harness/run_app.cjs <page.html> <corpus.json> <out.json>
// Drives the page's own engine entry points on every corpus item and writes the raw numbers.
//   two-stage : the page's runAnalysis() (the "Run analysis" button handler), with the form fields
//               set as a user would set them; numbers read from APP.results.
//   one-stage continuous : runOneStageIPD() (the page's public one-stage runner).
//   one-stage binary     : OneStageGLMM.fitBinary().
// No statistic is computed here.
const fs = require('node:fs');
const { loadPage } = require('./page.cjs');

const [pageFile, corpusFile, outFile] = process.argv.slice(2);
const corpus = JSON.parse(fs.readFileSync(corpusFile, 'utf8'));
const page = loadPage(pageFile);
const { run, sandbox, els } = page;

function rowsOf(cols) {
  const keys = Object.keys(cols);
  const n = cols[keys[0]].length;
  const out = new Array(n);
  for (let i = 0; i < n; i++) { const r = {}; for (const k of keys) r[k] = cols[k][i]; out[i] = r; }
  return out;
}
const num = (v) => (typeof v === 'number' ? v : (v === null || v === undefined ? null : Number(v)));
function setField(id, value) { const e = sandbox.document.getElementById(id); e.value = value; }
function setCheck(id, value) { const e = sandbox.document.getElementById(id); e.checked = value; }

const out = { page: pageFile.replace(/\\/g, '/').split('/').slice(-3).join('/'), loaded: page.loaded, two_stage: {}, studies: {}, lmm: {}, glmm: {}, spec: {}, errors: [] };
const datasets = Object.fromEntries(corpus.two_stage.map(d => [d.id, d]));

for (const cfg of corpus.configs) {
  const d = datasets[cfg.dataset];
  try {
    sandbox.__rows = rowsOf(d.rows);
    run('APP.data = __rows; APP.results = null; APP.analysisRunning = false;');
    setField('varStudy', 'study'); setField('varTreatment', 'treatment');
    setField('varTime', d.outcome === 'survival' ? 'time' : '');
    setField('varEvent', d.outcome === 'continuous' ? 'outcome' : 'event');
    setField('outcomeType', d.outcome); setField('analysisApproach', 'two-stage');
    setField('effectMeasure', d.outcome === 'binary' ? 'OR' : (d.outcome === 'survival' ? 'HR' : 'MD'));
    setField('reMethod', cfg.method); setField('confLevel', '0.95'); setCheck('useHKSJ', cfg.hksj);
    run('runAnalysis()');
    const res = run('APP.results');
    if (!res || !res.pooled) { out.errors.push({ id: cfg.id, error: 'no APP.results after runAnalysis', log: page.log.slice(-3) }); continue; }
    const p = res.pooled;
    out.two_stage[cfg.id] = {
      est: num(p.pooled), se: num(p.se), ci_lb: num(p.lower), ci_ub: num(p.upper), pval: num(p.pValue),
      tau2: num(p.tau2), I2: num(p.I2), H2: num(p.H2), Q: num(p.Q), QEp: num(p.pQ),
      pi_lb: res.pi ? num(res.pi.lower) : null, pi_ub: res.pi ? num(res.pi.upper) : null
    };
    if (cfg.method === 'REML' && !cfg.hksj) {
      out.studies[d.id] = res.studies.map(s => ({ study: String(s.study), yi: num(s.effect), vi: num(s.variance) }));
    }
  } catch (e) {
    out.errors.push({ id: cfg.id, error: String((e && e.message) || e).slice(0, 300) });
  }
}

for (const d of corpus.lmm) {
  try {
    sandbox.__rows = rowsOf(d.rows); sandbox.__cov = d.covariates || [];
    const r = run('runOneStageIPD(__rows, "outcome", "treatment", "study", __cov)');
    if (!r || r.error) { out.errors.push({ id: d.id, error: 'runOneStageIPD: ' + (r && r.error) }); continue; }
    const md = r.model_details || r;
    const re = md.randomEffects || {};
    out.lmm[d.id] = {
      est: num(r.pooled_effect), se: num(r.SE), ci_lb: num(r.CI_lower), ci_ub: num(r.CI_upper), pval: num(r.p_value),
      reports_Q: Number.isFinite(num(r.Q)), Q: num(r.Q), Q_pvalue: num(r.Q_pvalue), I2: num(r.I2),
      pi_lb: r.prediction_interval ? num(r.prediction_interval.lower) : null, pi_ub: r.prediction_interval ? num(r.prediction_interval.upper) : null,
      tau1sq: num(re.tau1_sq), tau0sq: num(re.tau0_sq), cov01: num(re.cov01), sigma2: num(re.sigma_sq),
      converged: md.convergence ? !!md.convergence.converged : null, iterations: md.convergence ? num(md.convergence.iterations) : null,
      method_label: r.method || null
    };
  } catch (e) { out.errors.push({ id: d.id, error: String((e && e.message) || e).slice(0, 300) }); }
}

for (const d of corpus.glmm) {
  try {
    sandbox.__rows = rowsOf(d.rows); sandbox.__cov = d.covariates || [];
    const r = run('OneStageGLMM.fitBinary(__rows, "event", "treatment", "study", __cov, {})');
    if (!r || r.error) { out.errors.push({ id: d.id, error: 'fitBinary: ' + (r && r.error) }); continue; }
    const t = r.treatment || {};
    out.glmm[d.id] = {
      est: num(t.logOR), se: num(t.se), pval: num(t.pValue), ci_lb: t.CI_logScale ? num(t.CI_logScale[0]) : null, ci_ub: t.CI_logScale ? num(t.CI_logScale[1]) : null,
      tau2: num(r.tau2),
      reports_treatment_pi: Array.isArray(t.predictionInterval_logScale) && t.predictionInterval_logScale.every(Number.isFinite),
      reports_treatment_I2: Number.isFinite(r.I2),
      pi_lb: t.predictionInterval_logScale ? num(t.predictionInterval_logScale[0]) : null,
      pi_ub: t.predictionInterval_logScale ? num(t.predictionInterval_logScale[1]) : null,
      I2: num(r.I2),
      converged: r.convergence ? !!r.convergence.converged : null, iterations: r.convergence ? num(r.convergence.iterations) : null
    };
  } catch (e) { out.errors.push({ id: d.id, error: String((e && e.message) || e).slice(0, 300) }); }
}

// Specification checks (PREREG section 5)
try {
  // S3: the one-stage entry points named by the page's own UI exist at page (global) scope
  out.spec.S3 = { runOneStageAnalysis: run('typeof runOneStageAnalysis'), runOneStageIPDMA: run('typeof runOneStageIPDMA'), runOneStageIPD: run('typeof runOneStageIPD') };
  // S4: selecting analysisApproach = one-stage in the main form must not silently return the two-stage result
  const d = datasets['TS-continuous-k05-het'];
  const runWith = (approach) => {
    sandbox.__rows = rowsOf(d.rows);
    run('APP.data = __rows; APP.results = null; APP.analysisRunning = false;');
    setField('varStudy', 'study'); setField('varTreatment', 'treatment'); setField('varTime', ''); setField('varEvent', 'outcome');
    setField('outcomeType', 'continuous'); setField('analysisApproach', approach); setField('effectMeasure', 'MD');
    setField('reMethod', 'REML'); setField('confLevel', '0.95'); setCheck('useHKSJ', false);
    run('runAnalysis()');
    const r = run('APP.results');
    return r && r.pooled ? { est: num(r.pooled.pooled), se: num(r.pooled.se), tau2: num(r.pooled.tau2) } : null;
  };
  const a = runWith('two-stage'), b = runWith('one-stage');
  out.spec.S4 = { two_stage: a, one_stage_selected: b, identical: !!(a && b && a.est === b.est && a.se === b.se && a.tau2 === b.tau2) };
} catch (e) { out.errors.push({ id: 'spec', error: String((e && e.message) || e).slice(0, 300) }); }

out.n = { two_stage: Object.keys(out.two_stage).length, studies: Object.keys(out.studies).length, lmm: Object.keys(out.lmm).length, glmm: Object.keys(out.glmm).length, errors: out.errors.length };
fs.writeFileSync(outFile, JSON.stringify(out, null, 1));
console.log(JSON.stringify(out.n), 'blocks', page.loaded.filter(b => b.status === 'ok').length + '/' + page.loaded.length, 'rss_MB', (process.memoryUsage().rss / 1048576).toFixed(0));
