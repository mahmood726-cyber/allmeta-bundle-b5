// Compare re-run outputs with the committed repository results (upstream/realipd/*.json).
//   node harness/rerun_compare.cjs <upstream_dir> <rerun_dir> <out.csv>
// Per script: committed rows that do not depend on cBioPortal data are the denominator; a row is reproduced when the
// re-computed row with the same key is deep-equal (every committed rounded value identical).
'use strict';
const fs = require('fs'), path = require('path');
const [UP, RR, OUTCSV] = process.argv.slice(2);
const JOBS = require('./rerun_jobs.json');
const get0 = (o, p) => p ? p.split('.').reduce((a, k) => a == null ? a : a[k], o) : o;
// a keyed object (sensitivity_anchors.by_K) is read as rows {K: key, ...value}
const get = (o, p) => { const v = get0(o, p); return (v && !Array.isArray(v) && typeof v === 'object') ? Object.entries(v).map(([k, x]) => Object.assign({ K: k }, x)) : v; };
const canon = (v) => JSON.stringify(v, (k, x) => (x && typeof x === 'object' && !Array.isArray(x))
  ? Object.keys(x).sort().reduce((a, kk) => (a[kk] = x[kk], a), {}) : x);
const q = (s) => '"' + String(s).replace(/"/g, "'") + '"';
const rows = ['script,key,status,detail'];
const summary = {};
for (const [name, file, lp, key] of JOBS) {
  const com = JSON.parse(fs.readFileSync(path.join(UP, 'realipd', file), 'utf8'));
  const cl = get(com, lp) || [];
  const rpath = path.join(RR, file);
  if (!fs.existsSync(rpath)) { summary[name] = { reproduced: 0, comparable: null, note: 'no re-run output' }; rows.push(name + ',,NO_OUTPUT,'); continue; }
  const re = JSON.parse(fs.readFileSync(rpath, 'utf8'));
  const rmap = new Map((get(re, lp) || []).map(r => [String(r[key]), r]));
  // sensitivity_anchors.by_K aggregates over its own dataset list: comparable only if that list has no cBioPortal set
  const anchorsCbio = name === 'sensitivity_anchors' && JSON.stringify(com.datasets || []).includes('cbio');
  let n = 0, ok = 0, cb = 0;
  for (const c of cl) {
    const k = String(c[key]);
    if (k.startsWith('cbio') || c.tcga === true || anchorsCbio) { cb++; rows.push(name + ',' + k + ',NOT_RECOMPUTABLE_CBIO,'); continue; }
    n++;
    const r = rmap.get(k);
    if (!r) { rows.push(name + ',' + k + ',MISSING_IN_RERUN,'); continue; }
    if (canon(r) === canon(c)) { ok++; rows.push(name + ',' + k + ',REPRODUCED,'); continue; }
    const diffs = Object.keys(c).filter(f => canon(c[f]) !== canon(r[f])).map(f => f + ': ' + canon(c[f]) + ' vs ' + canon(r[f])).join(' | ');
    rows.push(name + ',' + k + ',DIFFERS,' + q(diffs.slice(0, 900)));
  }
  summary[name] = { reproduced: ok, comparable: n, cbio_rows_not_recomputable: cb, committed_rows: cl.length };
}
fs.writeFileSync(OUTCSV, rows.join('\n') + '\n');
fs.writeFileSync(OUTCSV.replace(/\.csv$/, '_summary.json'), JSON.stringify(summary, null, 1));
for (const k in summary) console.log(k + ': ' + summary[k].reproduced + '/' + summary[k].comparable + ' rows reproduced (' +
  (summary[k].cbio_rows_not_recomputable == null ? '-' : summary[k].cbio_rows_not_recomputable) + ' cBioPortal rows not re-computable)');
