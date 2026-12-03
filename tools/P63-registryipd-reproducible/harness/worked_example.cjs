// Worked example: RADIANT-4 (NCT01524783) as bundled in the page's examples (ClinicalTrials.gov results record,
// US federal government work). Runs the page engine (default = QP when total events are posted; Guyot;
// anchor-exact) and writes the pseudo-IPD for R plus the engine's own summaries.
//   node harness/worked_example.cjs <page.html> <out.json>
'use strict';
const fs = require('fs');
const { loadPage } = require('./page.cjs');
const [pageFile, outFile] = process.argv.slice(2);
const { RIPD, EXAMPLES } = loadPage(pageFile);
const _ = RIPD._;
const trial = EXAMPLES.realOnc.trial;
const out = { nct_id: trial.nct_id, registry: { hr: trial.hr, arms: trial.arms.map(a => ({ arm_id: a.arm_id, label: a.label, role: a.role, N: a.N, total_events: a.total_events })) }, methods: {} };
for (const m of ['default', 'guyot', 'anchor-exact']) {
  const r = RIPD.reconstruct(JSON.parse(JSON.stringify(trial)), m === 'default' ? {} : { method: m });
  const e = r.arms.find(a => a.role === 'experimental'), c = r.arms.find(a => a.role === 'comparator');
  const cx = _.coxLogHR(e.ipd.map(x => ({ time: x.time, status: x.status, x: 1 })).concat(c.ipd.map(x => ({ time: x.time, status: x.status, x: 0 }))));
  out.methods[m] = {
    method_used: r.method, badge: r.audit.badge,
    events: [e.ipd.filter(x => x.status === 1).length, c.ipd.filter(x => x.status === 1).length],
    N: [e.ipd.length, c.ipd.length],
    median_interp: [_.medianFromKM(_.kmFromIPD(e.ipd), { interpolate: true }), _.medianFromKM(_.kmFromIPD(c.ipd), { interpolate: true })],
    hr_engine: Math.exp(cx.beta),
    ipd: { exp: e.ipd.map(x => [x.time, x.status]), ctl: c.ipd.map(x => [x.time, x.status]) },
  };
}
fs.writeFileSync(outFile, JSON.stringify(out));
for (const m in out.methods) { const o = out.methods[m]; console.log(`${m} (${o.method_used}): events ${o.events.join('/')} HR ${o.hr_engine.toFixed(3)} medians ${o.median_interp.map(x => x == null ? 'NR' : x.toFixed(2)).join('/')}`); }
