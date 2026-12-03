// Scope B capture: run the rmst-meta dashboard (rmst-meta.html) UNMODIFIED in a Node VM with linkedom.
//   node capture_b.cjs <rmst-meta.html> <inputs.json> <out.json>
// inputs.json: [{id, csv}]  csv = exact text pasted into #csv-area (the page's CSV import decides two-arm vs difference mode).
// Per input: paste CSV, click #importCsvBtn, click #runAnalysis (the page's own handlers), then record the global
// `lastResults`, the #dataErrors text and the rendered result strings.
// Browser behaviour emulated (linkedom lacks it; documented in README): <select>.value setter selects the matching option;
// <input type=number>.value returns "" unless the attribute is a valid floating-point number (HTML value sanitization).
'use strict';
let restoreConsole = () => {};
const fs = require('fs'), vm = require('vm');
const { parseHTML } = require('linkedom');
const [pageFile, inFile, outFile] = process.argv.slice(2);
const html = fs.readFileSync(pageFile, 'utf8');
const VALID_FLOAT = /^-?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][-+]?\d+)?$/;

function boot() {
  const { window, document } = parseHTML(html);
  const errors = [], warns = [];
  const SelProto = Object.getPrototypeOf(document.createElement('select'));
  const getSel = Object.getOwnPropertyDescriptor(SelProto, 'value') || Object.getOwnPropertyDescriptor(Object.getPrototypeOf(SelProto), 'value');
  Object.defineProperty(SelProto, 'value', { configurable: true,
    get() { const o = this.querySelector('option[selected]') || this.querySelector('option'); return o ? o.getAttribute('value') : ''; },
    set(v) { for (const o of this.querySelectorAll('option')) { if (o.getAttribute('value') === String(v)) o.setAttribute('selected', ''); else o.removeAttribute('selected'); } } });
  const InProto = Object.getPrototypeOf(document.createElement('input'));
  Object.defineProperty(InProto, 'value', { configurable: true,
    get() { const v = this.hasAttribute('data-live') ? this.getAttribute('data-live') : (this.getAttribute('value') || ''); return this.getAttribute('type') === 'number' ? (VALID_FLOAT.test(v.trim()) ? v.trim() : '') : v; },
    set(v) { this.setAttribute('data-live', String(v)); } });
  void getSel;
  window.matchMedia = () => ({ matches: false, addEventListener() {}, removeEventListener() {} });
  // linkedom's window proxies Node's globalThis: collect page console output by swapping the methods (restored before reporting)
  const realConsole = { ...console }; Object.assign(console, { log() {}, info() {}, warn: (...a) => warns.push(a.join(' ')), error: (...a) => errors.push(a.join(' ')) });
  restoreConsole = () => Object.assign(console, realConsole);
  window.localStorage = { getItem: () => null, setItem() {}, removeItem() {} };
  window.location = { pathname: '/rmst-meta/rmst-meta.html', href: 'http://localhost/rmst-meta/rmst-meta.html', search: '', hash: '' };
  window.window = window; window.self = window;
  for (const k of ['setTimeout', 'clearTimeout', 'Math', 'JSON', 'Number', 'String', 'Array', 'Object', 'isFinite', 'parseFloat',
    'parseInt', 'isNaN', 'Error', 'TypeError', 'RangeError', 'Date', 'RegExp', 'Promise']) window[k] = globalThis[k];
  window.Blob = class { constructor(p, o) { this.parts = p; this.type = (o || {}).type; } };
  window.URL = { createObjectURL: () => 'blob:x', revokeObjectURL() {} };
  window.XMLSerializer = class { serializeToString(el) { return el.outerHTML; } };
  const ctx = vm.createContext(window);
  const loaded = [];
  for (const s of document.querySelectorAll('script')) {
    if (s.getAttribute('src')) { loaded.push({ src: s.getAttribute('src'), skipped: 'external' }); continue; }
    try { vm.runInContext(s.textContent, ctx, { filename: 'rmst-meta.html:inline' }); loaded.push({ src: 'inline', ok: true }); }
    catch (e) { loaded.push({ src: 'inline', error: String(e && e.stack || e) }); }
  }
  return { window, document, ctx, errors, warns, loaded };
}

const inputs = JSON.parse(fs.readFileSync(inFile, 'utf8'));
const B = boot();
const { window, document, ctx } = B;
const click = el => el.dispatchEvent(new window.Event('click', { bubbles: true }));
const txt = id => { const e = document.getElementById(id); return e ? e.textContent : null; };
const out = { page: 'rmst-meta.html', scripts: B.loaded, results: [] };
for (const inp of inputs) {
  vm.runInContext('lastResults = null;', ctx);
  document.getElementById('csv-area').value = inp.csv;
  click(document.getElementById('importCsvBtn'));
  const mode = document.getElementById('inputMode').value;
  const nRows = document.querySelectorAll('#studyContainer .study-row').length;
  let runError = null;
  try { click(document.getElementById('runAnalysis')); } catch (e) { runError = String(e); }
  const meta = vm.runInContext('lastResults', ctx);
  const plain = meta ? JSON.parse(JSON.stringify(meta, (k, v) => (typeof v === 'number' && !isFinite(v)) ? String(v) : v)) : null;
  out.results.push({ id: inp.id, mode, nRows, runError, meta: plain, dataErrors: txt('dataErrors'),
    pooledStats: txt('pooledStats'), hetStats: txt('hetStats'), compare: txt('compareResult'), hksj: txt('hksjResult'),
    pi: txt('piResult'), loo: [...document.querySelectorAll('#looBody tr')].map(tr => [...tr.querySelectorAll('td')].map(td => td.textContent)),
    tauSens: txt('tauSensResult'), tauSensShown: document.getElementById('tauSensCard').style.display !== 'none',
    egger: txt('eggerResult'), resultsTable: txt('resultsTableWrap'), rCode: txt('rCode') });
}
out.consoleErrors = B.errors; out.consoleWarns = B.warns;
restoreConsole();
fs.writeFileSync(outFile, JSON.stringify(out, null, 1));
process.stdout.write(`captured ${out.results.length} configurations; script: ${B.loaded.map(s => s.ok ? 'ok' : (s.error || s.skipped)).join(', ')}; console errors ${B.errors.length}, warnings ${B.warns.length}\n`);
