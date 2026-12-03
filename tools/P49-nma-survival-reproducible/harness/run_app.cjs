'use strict';
// node harness/run_app.cjs <appDir> <corpus.json> <out.json>
// For every case x cc x model: fresh page load, the corpus text typed into the page's textarea, model and cc set in
// the page's controls, the page's own Fit button handler called. The engine result the page used is recorded by a
// pass-through wrapper on window.AlmNmaSurvivalNPH.fit (full precision); the rendered tables are read from the document.
const fs = require('node:fs');
const path = require('node:path');
const { loadPage } = require('./page.cjs');

const [appDir, corpusFile, outFile] = process.argv.slice(2);
const pageFile = path.join(appDir, 'nma-survival-nph', 'index.html');
const corpus = JSON.parse(fs.readFileSync(corpusFile, 'utf8'));
const num = v => (typeof v === 'number' && !Number.isFinite(v) ? String(v) : v);
const clean = o => JSON.parse(JSON.stringify(o, (k, v) => num(v)));

function rendered(document) {
  const out = document.getElementById('out'), note = document.getElementById('note');
  const blocks = [];
  let cur = null;
  for (const c of out.children) {
    if (c.tagName === 'H3') { cur = { heading: c.textContent, rows: [] }; blocks.push(cur); }
    else if (c.tagName === 'TABLE') {
      const tb = c.children.find(x => x.tagName === 'TBODY');
      for (const tr of tb.children) cur.rows.push(tr.children.map(td => td.textContent));
    }
  }
  return { blocks, note: { hidden: note.hidden, text: note.textContent } };
}

const configs = {};
let loaded = null;
for (const cs of corpus.cases) for (const cc of cs.cc) for (const model of cs.models) {
  const key = [cs.id, model, String(cc)].join('|');
  let pg;
  try { pg = loadPage(pageFile); } catch (e) { throw new Error('page load (built-in example run) failed: ' + e.message); }
  loaded = pg.loaded;
  const api = pg.ctx.AlmNmaSurvivalNPH, orig = api.fit;
  const calls = [];
  api.fit = function (rows, opts) {
    const rec = { nRows: rows.length, opts: clean(opts) };
    calls.push(rec);
    try { const r = orig.call(this, rows, opts); rec.result = clean(r); return r; }
    catch (e) { rec.error = String(e && e.message); throw e; }
  };
  const doc = pg.document;
  doc.getElementById('data').value = cs.text;
  doc.getElementById('model').value = model;
  doc.getElementById('cc').value = String(cc);
  const btn = doc.getElementById('run');
  if (!btn.listeners.click || btn.listeners.click.length !== 1) throw new Error('Fit button handler not found');
  let pageError = null;
  try { btn.listeners.click[0](); } catch (e) { pageError = String(e && e.message); }
  if (calls.length !== 1) throw new Error(key + ': expected one engine call, got ' + calls.length);
  configs[key] = { engine: calls[0], pageError, rendered: rendered(doc) };
}
fs.writeFileSync(outFile, JSON.stringify({ node: process.version, page: 'nma-survival-nph/index.html', scripts: loaded, configs }, null, 1) + '\n');
console.log('captured ' + Object.keys(configs).length + ' configurations from ' + appDir);
