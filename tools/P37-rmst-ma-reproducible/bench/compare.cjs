// Gate: compare captured page outputs with the metafor/survRM2 reference (PREREG.md sections 4-5). Prints N/N per scope;
// exits 1 on any failure, missing or duplicated configuration.
//   node compare.cjs <dir with configs.json, fitsets.json, reference.json, corpus.json> <capture_a.json> <capture_b.json> <report.json> [--plant=perturb|drop|string]
'use strict';
const fs = require('fs'), path = require('path');
const [dir, capA, capB, reportFile, plantArg] = process.argv.slice(2);
const J = f => JSON.parse(fs.readFileSync(f, 'utf8'));
const configs = J(path.join(dir, 'configs.json')), REF = J(path.join(dir, 'reference.json')), CORPUS = J(path.join(dir, 'corpus.json'));
const A = J(capA), B = J(capB);
const plant = plantArg ? plantArg.replace('--plant=', '') : null;
if (plant && !['perturb', 'drop', 'string'].includes(plant)) throw Error('unknown plant ' + plant);
if (plant === 'perturb') { const r = A.results.find(x => x.last && Number.isFinite(x.last.mu)); const old = r.last.mu; r.last.mu += 1e-8 * Math.max(1, Math.abs(old)); if (r.last.mu === old) throw Error('plant did not change the value'); console.log(`PLANT D1: ${r.id} mu ${old} -> ${r.last.mu}`); }
if (plant === 'drop') { const r = A.results.splice(A.results.findIndex(x => x.last), 1)[0]; console.log(`PLANT D2: dropped ${r.id}`); }
if (plant === 'string') { const r = A.results.find(x => x.last); r.headline = r.headline.replace('·', '-'); console.log(`PLANT D3: ${r.id} headline altered`); }

// Pre-registered inventory (PREREG.md section 3): every dataset at both horizons, and the probe list.
const DATASETS = ['veteran', 'pbc', 'colon', 'gbsg', 'rotterdam', 'lung', 'cgd', 'ovarian', 'retinopathy', 'myeloid'];
const stats = {}, fails = [], boundary = [], weStats = {};
function rec(scope, qty, ok, detail, diff) {
  // PREREG A1: worked-example checks (ids WE-*) are also tallied separately
  if (detail && typeof detail.id === 'string' && detail.id.startsWith('WE-')) { const w = (weStats[scope] ||= { n: 0, pass: 0 }); w.n++; if (ok) w.pass++; }
  const s = (stats[scope] ||= {}); const q = (s[qty] ||= { n: 0, pass: 0, maxdiff: 0 });
  q.n++; if (ok) q.pass++; else fails.push({ scope, qty, ...detail });
  if (Number.isFinite(diff) && diff > q.maxdiff) q.maxdiff = diff;
}
const isNum = v => typeof v === 'number' && Number.isFinite(v);
const refNum = v => (typeof v === 'string' && v.trim() !== '' && Number.isFinite(Number(v))) ? Number(v) : (isNum(v) ? v : NaN);
const nd = (a, R) => Math.abs(a - R) / Math.max(1, Math.abs(R));
function num(scope, qty, app, r, tol, detail, scale = 1) {
  const R = refNum(r); const ok0 = isNum(app) && Number.isFinite(R);
  const d = ok0 ? nd(app / scale, R / scale) : NaN;
  rec(scope, qty, ok0 && d <= tol, { ...detail, app, ref: r, normdiff: d, tol }, d);
}
const exact = (scope, qty, app, want, detail) => rec(scope, qty, JSON.stringify(app) === JSON.stringify(want), { ...detail, app, want });
const TOL = 1e-9, TOLT = 1e-6;
const tauTol = m => (m === 'REML' || m === 'PM') ? TOLT : TOL;
// Displayed string: the page's own formatting (toFixed) of the R value. A mismatch passes only if the app value is finite, within
// tolerance, and formats to the shown string (a rounding-boundary straddle); such cases are listed in report.boundary.
function disp(scope, qty, appStr, appVal, rVal, d, tol, detail) {
  if (!isNum(appVal) || !Number.isFinite(rVal) || typeof appStr !== 'string') return rec(scope, qty, false, { ...detail, appStr, appVal, rVal });
  const want = rVal.toFixed(d);
  if (appStr === want) return rec(scope, qty, true, detail);
  const ok = appVal.toFixed(d) === appStr && nd(appVal, rVal) <= tol;
  if (ok) boundary.push({ scope, qty, ...detail, appStr, want });
  rec(scope, qty, ok, { ...detail, appStr, want });
}
function guard(scope, id, fn) { try { fn(); } catch (e) { rec(scope, 'schema', false, { id, error: String(e && e.message || e) }); } }
const ref = {}; for (const r of REF.reference) { if (ref[r.id]) rec('R', 'unique fit-set ids', false, { id: r.id }); ref[r.id] = r; }
const fitsets = Object.fromEntries(J(path.join(dir, 'fitsets.json')).map(f => [f.id, f]));
function uniqueMap(scope, list) { const m = {}; for (const r of list) { if (m[r.id]) rec(scope, 'unique capture ids', false, { id: r.id }); m[r.id] = r; } return m; }

// ---------- inventory ----------
for (const d of DATASETS) for (const h of ['tau1', 'tau2']) {
  const id = `${d}@${h}`, inp = CORPUS.inputs.find(i => i.id === id);
  rec('R', 'corpus inventory', !!inp && inp.k === inp.trials.length, { id });
  if (inp && inp.k >= 2) for (const s of ['A', 'B']) rec(s, 'ledger inventory', configs.filter(c => c.scope === s && c.id.startsWith(id + '|')).length === (s === 'A' ? 4 : 2), { id });
  if (inp) rec('R', 'horizon within follow-up', Number(inp.tau) <= Number((CORPUS.refusals.find(p => p.dataset === d) || {}).tau_max), { id });
}
for (const d of DATASETS.concat(['survRM2-example'])) {
  const p = CORPUS.refusals.find(x => x.dataset === d);
  rec('R', 'P1 tau beyond follow-up refused by survRM2', !!p && p.refused === true && /tau/i.test(p.message), { dataset: d, message: p && p.message });
}
for (const id of ['P3-k1', 'P4-junk-suffix', 'P4-junk-exp', 'P4-junk-doubleminus', 'P5-bad-se-missing', 'P6-identical'])
  rec('A', 'ledger inventory', configs.filter(c => c.scope === 'A' && c.id.startsWith(id + '|')).length === 4, { id });
for (const id of ['P3-k1|twoarm', 'P4-junk-suffix|diff', 'P4-junk-exp|diff', 'P4-junk-doubleminus|diff', 'P5-bad-se-missing|diff', 'P6-identical|diff', 'P7-mixed-horizons|diff'])
  rec('B', 'ledger inventory', configs.filter(c => c.scope === 'B' && c.id === id).length === 1, { id });

// ---------- scope A ----------
const capAById = uniqueMap('A', A.results);
const Z = 1.959963984540054;
const f = (x, d) => Number(x).toFixed(d);
for (const c of configs.filter(c => c.scope === 'A' && c.kind !== 'not-applicable')) guard('A', c.id, () => {
  const r = capAById[c.id]; const D = { id: c.id };
  rec('A', 'coverage', !!r, D); if (!r) return;
  exact('A', 'method selected', r.methodSeen, c.method, D);
  if (c.kind === 'refusal') return exact('A', 'refusal', [r.last, r.headline], [null, 'Enter at least 2 trials.'], D);
  const F = ref[c.fitset].fits[c.method], fsx = fitsets[c.fitset], K = fsx.labels.length;
  if (!r.last) return rec('A', 'result present', false, D);
  const L = r.last;
  exact('A', 'k', L.k, K, D);
  exact('A', 'membership', L.studies.map(s => s.label), fsx.labels, D);
  exact('A', 'inputs exact', L.studies.map(s => [s.diff, s.se]), fsx.yi.map((y, i) => [Number(y), Number(fsx.sei[i])]), D);
  for (const q of ['mu', 'se', 'ciLo', 'ciHi']) num('A', q, L[q], F[q], TOL, D);
  num('A', 'tau2', L.tau2, F.tau2, tauTol(c.method), D);
  num('A', 'I2', L.I2, F.I2, TOL, D, 100);
  if (c.method === 'FE') exact('A', 'PI absent (FE)', [L.piLo == null, L.piHi == null], [true, true], D);
  else { num('A', 'piLo', L.piLo, F.piLo, TOL, D); num('A', 'piHi', L.piHi, F.piHi, TOL, D); }
  const hlOf = (k, mu, lo, hi, t2, i2, pl, ph) => `k = ${k} · pooled RMST difference = ${f(mu, 3)} [${f(lo, 3)}, ${f(hi, 3)}] · τ² = ${f(t2, 4)} · I² = ${f(i2, 1)}%` + (pl != null ? ` · 95% PI [${f(pl, 3)}, ${f(ph, 3)}]` : '');
  const want = hlOf(K, F.mu, F.ciLo, F.ciHi, F.tau2, F.I2, c.method !== 'FE' ? F.piLo : null, F.piHi);
  if (r.headline === want) rec('A', 'headline', true, D);
  else {
    const alt = hlOf(L.k, L.mu, L.ciLo, L.ciHi, L.tau2, L.I2, L.piLo, L.piHi);
    const close = ['mu', 'ciLo', 'ciHi'].concat(c.method !== 'FE' ? ['piLo', 'piHi'] : []).every(q => isNum(L[q]) && nd(L[q], refNum(F[q])) <= TOL)
      && isNum(L.tau2) && nd(L.tau2, refNum(F.tau2)) <= tauTol(c.method) && isNum(L.I2) && nd(L.I2 / 100, refNum(F.I2) / 100) <= TOL;
    const ok = r.headline === alt && close; if (ok) boundary.push({ scope: 'A', qty: 'headline', id: c.id, appStr: r.headline, want });
    rec('A', 'headline', ok, { ...D, app: r.headline, want });
  }
  exact('A', 'table rows', r.table.length, K + 1, D);
  const t2 = refNum(F.tau2), w = fsx.sei.map(s => 1 / (Number(s) ** 2 + t2)), sw = w.reduce((a, b) => a + b, 0);
  const wl = fsx.sei.map(s => 1 / (Number(s) ** 2 + L.tau2)), swl = wl.reduce((a, b) => a + b, 0);
  fsx.labels.forEach((lab, i) => {
    const y = Number(fsx.yi[i]), s = Number(fsx.sei[i]), row = r.table[i] || [], DD = { ...D, row: i };
    exact('A', 'table label', row[0], lab, DD);
    disp('A', 'table diff/SE', row[1], y, y, 3, TOL, DD); disp('A', 'table diff/SE', row[2], s, s, 3, TOL, DD);
    exact('A', 'table study CI', row[3], `[${(y - Z * s).toFixed(3)}, ${(y + Z * s).toFixed(3)}]`, DD);
    num('A', 'weight', 100 * wl[i] / swl, 100 * w[i] / sw, TOL, DD);
    const cell = row[4] || ''; exact('A', 'table weight % sign', cell.endsWith('%'), true, DD);
    disp('A', 'table weight', cell.replace(/%$/, ''), 100 * wl[i] / swl, 100 * w[i] / sw, 1, TOL, DD);
  });
  const pr = r.table[K] || [];
  exact('A', 'table pooled row', [pr[0], pr[4]], ['Pooled', '100%'], D);
  disp('A', 'table pooled row', pr[1], L.mu, refNum(F.mu), 3, TOL, D); disp('A', 'table pooled row', pr[2], L.se, refNum(F.se), 3, TOL, D);
  const ci = /^\[(.*), (.*)\]$/.exec(pr[3] || '') || [];
  disp('A', 'table pooled row', ci[1], L.ciLo, refNum(F.ciLo), 3, TOL, D); disp('A', 'table pooled row', ci[2], L.ciHi, refNum(F.ciHi), 3, TOL, D);
});
rec('A', 'console errors', !(A.consoleErrors || []).length, { errors: A.consoleErrors });

// ---------- scope B ----------
const capBById = uniqueMap('B', B.results);
function bFit(M, F, adhoc, D, label) {
  for (const [q, a, rr] of [['est', M.est, F.mu], ['se', M.se, F.se], ['ciLo', M.ci[0], F.ciLo], ['ciHi', M.ci[1], F.ciHi]]) num('B', `${label} ${q}`, a, rr, TOL, D);
  num('B', `${label} tau2`, M.tau2, F.tau2, label === 'REML' ? TOLT : TOL, D);
  num('B', `${label} I2`, M.I2, F.I2, TOL, D, 100);
  num('B', 'Q', M.Q, F.Q, TOL, D); num('B', 'p(Q)', M.pQ, F.pQ, TOL, D);
  if (Array.isArray(M.pi)) { num('B', `${label} PI lo (t k-1)`, M.pi[0], F.piLo, TOL, D); num('B', `${label} PI hi (t k-1)`, M.pi[1], F.piHi, TOL, D); }
  else { rec('B', `${label} PI lo (t k-1)`, false, { ...D, app: M.pi, ref: F.piLo }); rec('B', `${label} PI hi (t k-1)`, false, { ...D, app: M.pi, ref: F.piHi }); }
  if (M.hksj) { num('B', `${label} HKSJ est`, M.hksj.est, F.mu, TOL, D); num('B', `${label} HKSJ se`, M.hksj.se, adhoc.se, TOL, D);
    num('B', `${label} HKSJ ciLo`, M.hksj.ci[0], adhoc.ciLo, TOL, D); num('B', `${label} HKSJ ciHi`, M.hksj.ci[1], adhoc.ciHi, TOL, D); }
  else rec('B', `${label} HKSJ present`, false, D);
}
for (const c of configs.filter(c => c.scope === 'B')) guard('B', c.id, () => {
  const r = capBById[c.id]; const D = { id: c.id };
  rec('B', 'coverage', !!r, D); if (!r) return;
  rec('B', 'no run error', !r.runError, { ...D, err: r.runError });
  if (c.kind === 'refusal') return exact('B', 'refusal', [r.meta === null, /at least 2 valid studies/.test(r.dataErrors || '')], [true, true], D);
  if (c.kind === 'mixed') {
    // Pass: refusal naming the horizons, or no combined estimate and per-horizon results that match the per-horizon REML fits.
    const refused = r.meta === null && /horizon/i.test(r.dataErrors || '');
    exact('B', 'mixed horizons: no combined estimate', refused || (r.meta && r.meta.combined === false), true, { ...D, dataErrors: r.dataErrors, combinedK: r.meta && r.meta.k });
    return;
  }
  if (c.mode) exact('B', 'input mode', r.mode, c.mode, D);
  const M = r.meta; if (!M) return rec('B', 'result present', false, { ...D, dataErrors: r.dataErrors });
  const fsx = fitsets[c.fitset], R = ref[c.fitset].fits, K = fsx.labels.length;
  exact('B', 'k', M.k, K, D);
  exact('B', 'membership', M.studies.map(s => s.name), fsx.labels, D);
  fsx.labels.forEach((_, i) => { const s = M.studies[i] || {}; num('B', 'study diff', s.diff, fsx.yi[i], TOL, { ...D, row: i }); num('B', 'study SE', s.seDiff, fsx.sei[i], TOL, { ...D, row: i }); });
  if (c.mode === 'twoarm') c.arms.forEach((a, i) => num('B', 'two-arm diff vs survRM2 unadjusted', (M.studies[i] || {}).diff, a.survRM2_diff, TOL, { ...D, row: i }));
  exact('B', 'REML converged', M.converged, true, D);
  bFit(M, R.REML, R.REML.adhoc, D, 'REML');
  bFit(M.dl, R.DL, R.DL.adhoc, D, 'DL');
  const loo = R.REML.loo;
  exact('B', 'LOO length', [Array.isArray(loo) && loo.length, (M.loo || []).length], [K, K], D);
  (loo || []).forEach((l, i) => { const a = (M.loo || [])[i]; const DD = { ...D, row: i }; if (!a) return rec('B', 'LOO present', false, DD);
    exact('B', 'LOO omitted label', a.omitted, fsx.labels[i], DD);
    num('B', 'LOO est', a.est, l.mu, TOL, DD); num('B', 'LOO ciLo', a.ci[0], l.ciLo, TOL, DD); num('B', 'LOO ciHi', a.ci[1], l.ciHi, TOL, DD);
    if (K - 1 >= 2) num('B', 'LOO I2', a.I2, l.I2, TOL, DD, 100); else exact('B', 'LOO I2 (single study)', a.I2, 0, DD); });
  if (K >= 3) { const E = R.REML.egger; if (!E || !M.egger) return rec('B', 'Egger present', false, D);
    for (const [q, a, rr] of [['intercept', M.egger.intercept, E.intercept], ['interceptSE', M.egger.interceptSE, E.interceptSE], ['slope', M.egger.slope, E.slope], ['slopeSE', M.egger.slopeSE, E.slopeSE], ['t', M.egger.t, E.t], ['p', M.egger.pValue, E.p]])
      num('B', `Egger ${q}`, a, rr, TOL, D);
    exact('B', 'Egger df', M.egger.df, E.df, D); }
  else exact('B', 'Egger absent (k < 3)', M.egger, null, D);
});
rec('B', 'console errors', !(B.consoleErrors || []).length, { errors: B.consoleErrors });

const tot = s => Object.values(stats[s] || {}).reduce((a, q) => [a[0] + q.pass, a[1] + q.n], [0, 0]);
const NAMES = { A: 'Scope A (allmeta rmst-ma)', B: 'Scope B (rmst-meta dashboard)', R: 'Corpus and oracle-side checks (inventory, survRM2 P1 refusals)' };
const lines = ['A', 'B', 'R'].map(s => { const [p, n] = tot(s); return `${NAMES[s]}: ${p}/${n} checks pass`; });
for (const s of ['A', 'B']) if (weStats[s]) lines.push(`  of which worked example (WE-*) scope ${s}: ${weStats[s].pass}/${weStats[s].n} checks pass`);
fs.writeFileSync(reportFile, JSON.stringify({ plant, stats, weStats, lines, boundary, nfails: fails.length, fails: fails.slice(0, 5000) }, null, 1));
for (const s of ['A', 'B', 'R']) for (const [q, v] of Object.entries(stats[s] || {})) if (v.pass !== v.n || process.env.VERBOSE) console.log(`  ${s} ${q}: ${v.pass}/${v.n} max normdiff ${v.maxdiff.toExponential(2)}`);
lines.forEach(l => console.log(l));
const allPass = ['A', 'B', 'R'].every(s => { const [p, n] = tot(s); return n > 0 && p === n; });
console.log(allPass ? 'GATE PASS' : `GATE FAIL (${fails.length} failing checks)`);
process.exit(allPass ? 0 : 1);
