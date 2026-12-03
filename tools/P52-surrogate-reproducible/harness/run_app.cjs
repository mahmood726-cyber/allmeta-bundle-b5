'use strict';
// node harness/run_app.cjs <app variant dir> <corpus.json> <out.json>
// For each configuration: fresh page, text typed into #f-data, #btn-run clicked, window.__lastSurrogate and the
// rendered result read back. Non-finite numbers are written as strings so that NaN is never confused with null.
const fs = require('node:fs');
const path = require('node:path');
const { loadPage, display } = require('./page.cjs');

const [variantDir, corpusFile, outFile] = process.argv.slice(2);
const page = path.join(variantDir, 'allmeta', 'surrogate-validation', 'index.html');
const corpus = JSON.parse(fs.readFileSync(corpusFile, 'utf8'));
const out = { page: path.relative(variantDir, page).split(path.sep).join('/'), loaded: null, configs: {} };
for (const c of corpus) {
  const { ctx, document, loaded } = loadPage(page);
  out.loaded = loaded;
  document.getElementById('f-data').value = c.text;
  document.getElementById('btn-run').fire('click');
  const r = ctx.window.__lastSurrogate;
  out.configs[c.id] = { result: r ? JSON.parse(JSON.stringify(r)) : null, display: display(document.getElementById('result').innerHTML) };
  if (r) {   // re-encode non-finite numbers that JSON.stringify would turn into null
    const fix = (src, dst) => { for (const key of Object.keys(src)) {
      const v = src[key];
      if (typeof v === 'number' && !isFinite(v)) dst[key] = String(v);
      else if (v && typeof v === 'object') fix(v, dst[key]);
    } };
    fix(r, out.configs[c.id].result);
  }
}
fs.mkdirSync(path.dirname(outFile), { recursive: true });
fs.writeFileSync(outFile, JSON.stringify(out, null, 1) + '\n');
console.log('captured', Object.keys(out.configs).length, 'configurations from', out.page, '; scripts:', out.loaded.join(', '));
