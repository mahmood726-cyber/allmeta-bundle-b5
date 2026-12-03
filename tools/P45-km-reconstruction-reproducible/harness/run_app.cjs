'use strict';
// node harness/run_app.cjs <app-dir> <corpus.json> <oracle.json> <out.json>
// For every configuration a FRESH copy of the page is loaded, the page's own text areas are filled
// (#curve, #risk, #tot-events) and the page's own run() (the Reconstruct button handler) is called.
// Captured: the page's IPD array, its _lastKM summary, and the page's kmFromIPD()/medianSurvival() applied
// (a) to the page's own IPD and (b) to the IPDfromKM IPD from refs (KM-engine checks Q10/Q11).
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { loadPage } = require('./page.cjs');

const [appDir, corpusFile, oracleFile, outFile] = process.argv.slice(2);
const pageFile = path.join(appDir, 'allmeta', 'km-reconstructor', 'index.html');
const corpus = JSON.parse(fs.readFileSync(corpusFile, 'utf8'));
const oracle = JSON.parse(fs.readFileSync(oracleFile, 'utf8'));

const num = (x) => (Number.isFinite(x) ? x : null);
function kmOf(ctx, ipd) {
  ctx.__ipd = ipd;
  const km = vm.runInContext('kmFromIPD(__ipd)', ctx);
  const med = vm.runInContext('medianSurvival(kmFromIPD(__ipd))', ctx);
  return { km_time: km.map(p => p.t), km_surv: km.map(p => p.s), median: num(med) };
}

const out = { page: path.relative(process.cwd(), pageFile).split(path.sep).join('/'), configs: {}, kprobes: {} };
let loadedList = null;
for (const cf of corpus.configs) {
  const P = loadPage(pageFile);
  loadedList = P.loaded;
  const ctx = P.ctx, doc = P.document;
  doc.getElementById('curve').value = cf.curve_txt;
  doc.getElementById('risk').value = cf.risk_txt;
  doc.getElementById('tot-events').value = cf.tot_events_txt;
  const rec = { id: cf.id };
  try {
    vm.runInContext('run()', ctx);
    const last = vm.runInContext('typeof _lastKM === "undefined" ? null : _lastKM', ctx);
    const ipd = vm.runInContext('IPD', ctx) || [];
    if (!last || last.refused) {
      rec.refused = true; rec.error = last && last.error ? String(last.error) : 'page produced no result';
    } else {
      rec.refused = false;
      rec.ipd_time = ipd.map(r => r.time); rec.ipd_status = ipd.map(r => r.event);
      rec.summary = { n: last.n_reconstructed, events: last.n_events, median: num(last.median_survival) };
      const own = kmOf(ctx, ipd);
      rec.km_time = own.km_time; rec.km_surv = own.km_surv; rec.km_median = own.median;
    }
  } catch (e) {
    rec.refused = true; rec.error = 'exception: ' + e.message;
  }
  const o = oracle.configs[cf.id];
  if (o && !o.refused) {                                   // KM engine on the IPDfromKM reconstruction
    const P2 = loadPage(pageFile);
    const oi = o.ipd_time.map((t, i) => ({ time: t, event: o.ipd_status[i] }));
    try { rec.km_on_oracle = kmOf(P2.ctx, oi); } catch (e) { rec.km_on_oracle = { error: e.message }; }
  }
  out.configs[cf.id] = rec;
}
for (const k of corpus.kprobes) {
  const P = loadPage(pageFile);
  const ipd = k.ipd.time.map((t, i) => ({ time: t, event: k.ipd.status[i] }));
  try { out.kprobes[k.id] = kmOf(P.ctx, ipd); } catch (e) { out.kprobes[k.id] = { error: e.message }; }
}
out.scripts_loaded = loadedList;
fs.writeFileSync(outFile, JSON.stringify(out, null, 1) + '\n');
console.log(`captured ${Object.keys(out.configs).length} configurations + ${Object.keys(out.kprobes).length} KM probes from ${out.page}`);
