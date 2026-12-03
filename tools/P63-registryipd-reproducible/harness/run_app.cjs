// Capture the page engine's outputs on the corpus.
//   node harness/run_app.cjs <page.html> <corpus_dir> <out.json>   (C1 rows read from upstream/dist/pseudo_ipd/ beside corpus_dir)
// C1: KM / medians / RMST / Cox on the committed registry pseudo-IPD (886 comparisons).
// C2: QP and Guyot reconstructions of every corpus arm.  AJ: Aalen-Johansen CIFs.
'use strict';
const fs = require('fs');
const path = require('path');
const { loadPage } = require('./page.cjs');

const [pageFile, corpusDir, outFile] = process.argv.slice(2);
const { RIPD, scripts } = loadPage(pageFile);
const _ = RIPD._;
let peak = 0; const mem = () => { const r = process.memoryUsage().rss; if (r > peak) peak = r; };

// ---- C1
const lines = fs.readFileSync(path.join(corpusDir, '..', 'upstream', 'dist', 'pseudo_ipd', 'registry_pseudo_ipd.csv'), 'utf8').trim().split(/\r?\n/);
const head = lines[0].split(',');
const iN = head.indexOf('nct'), iC = head.indexOf('comparison'), iA = head.indexOf('arm'), iT = head.indexOf('time'), iS = head.indexOf('status');
const comps = new Map();
for (let k = 1; k < lines.length; k++) {
  const c = lines[k].split(',');
  const id = c[iN] + '#' + c[iC];
  if (!comps.has(id)) comps.set(id, { exp: [], ctl: [] });
  comps.get(id)[c[iA]].push({ time: Number(c[iT]), status: Number(c[iS]) });
}
const c1 = {};
for (const [id, arms] of comps) {
  const out = {};
  const maxT = (a) => a.reduce((m, r) => Math.max(m, r.time), 0);
  const tau = Math.min(maxT(arms.exp), maxT(arms.ctl));
  for (const a of ['exp', 'ctl']) {
    const km = _.kmFromIPD(arms[a]);
    out[a] = { t: km.map(s => s.t), S: km.map(s => s.S), med: _.medianFromKM(km), medi: _.medianFromKM(km, { interpolate: true }), rmst: _.rmst(km, tau) };
  }
  out.tau = tau;
  const cx = _.coxLogHR(arms.exp.map(r => ({ time: r.time, status: r.status, x: 1 }))
    .concat(arms.ctl.map(r => ({ time: r.time, status: r.status, x: 0 }))));
  out.cox = { beta: cx.beta, penalized: !!cx.penalized, separated: !!cx.separated, converged: cx.converged == null ? null : !!cx.converged, iters: cx.iters };
  c1[id] = out; mem();
}

// ---- C2
const c2in = JSON.parse(fs.readFileSync(path.join(corpusDir, 'c2_inputs.json'), 'utf8'));
const rows = (ipd) => ipd.map(r => [r.time, r.status]);
const c2 = {};
for (const arm of c2in.arms) {
  const spec = { arm_id: arm.id, N: arm.N, total_events: arm.total_events, follow_up_max: arm.follow_up_max,
    km_points: arm.km_points, nar_points: arm.nar_points };
  const o = {};
  try { o.qp = rows(_.reconstructArmQP(JSON.parse(JSON.stringify(spec)), []).ipd); } catch (e) { o.qp_error = String(e.message); }
  try { const fl = []; o.guyot = rows(_.reconstructArmGuyot(JSON.parse(JSON.stringify(spec)), fl).ipd); o.guyot_flags = fl; } catch (e) { o.guyot_error = String(e.message); }
  c2[arm.id] = o; mem();
}

// ---- AJ
const ajin = JSON.parse(fs.readFileSync(path.join(corpusDir, 'aj_inputs.json'), 'utf8'));
const aj = {};
for (const cf of ajin.configs) {
  const ipd = cf.time.map((t, i) => ({ time: t, cause: cf.cause[i] }));
  const st = _.cifAalenJohansen(ipd);
  aj[cf.id] = { t: st.map(s => s.t), cif1: st.map(s => s.cif1), cif2: st.map(s => s.cif2) };
}
mem();
fs.writeFileSync(outFile, JSON.stringify({ page: path.basename(path.dirname(pageFile)) + '/' + path.basename(pageFile), scripts, c1, c2, aj }));
console.log(`captured ${pageFile}: c1 ${Object.keys(c1).length} comparisons, c2 ${Object.keys(c2).length} arms, aj ${Object.keys(aj).length}; peak RSS ${(peak / 1048576).toFixed(0)} MB`);
