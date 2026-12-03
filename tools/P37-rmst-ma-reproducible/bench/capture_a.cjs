// Scope A capture: run the allmeta rmst-ma page UNMODIFIED in a Node VM with linkedom, loading the page's scripts in page order.
//   node capture_a.cjs <allmeta-root> <inputs.json> <out.json>
// inputs.json: [{id, text, method}]  (text = exact textarea content; method in REML/PM/DL/FE)
// For each input: set #f-data, set #f-method, dispatch 'input' and 'change' (the page's own listeners call run()),
// then record window._almLastRMST(), the headline text and every result-table cell.
'use strict';
let restoreConsole = () => {};
const fs = require('fs'), path = require('path'), vm = require('vm');
const { parseHTML } = require('linkedom');
const [root, inFile, outFile] = process.argv.slice(2);
const pageDir = path.join(root, 'rmst-ma');
const html = fs.readFileSync(path.join(pageDir, 'index.html'), 'utf8');

function boot() {
  const { window, document } = parseHTML(html);
  const errors = [], warns = [];
  window.matchMedia = () => ({ matches: false, addEventListener() {}, removeEventListener() {}, addListener() {}, removeListener() {} });
  // linkedom's window proxies Node's globalThis: collect page console output by swapping the methods (restored before reporting)
  const realConsole = { ...console }; Object.assign(console, { log() {}, info() {}, warn: (...a) => warns.push(a.join(' ')), error: (...a) => errors.push(a.join(' ')) });
  restoreConsole = () => Object.assign(console, realConsole);
  window.localStorage = { getItem: () => null, setItem() {}, removeItem() {} };
  window.location = { pathname: '/allmeta/rmst-ma/index.html', href: 'http://localhost/allmeta/rmst-ma/index.html', protocol: 'http:', host: 'localhost', search: '', hash: '' };
  window.window = window; window.self = window; window.globalThis = window;
  window.setTimeout = setTimeout; window.clearTimeout = clearTimeout; window.queueMicrotask = queueMicrotask;
  window.Math = Math; window.JSON = JSON; window.Number = Number; window.String = String; window.Array = Array; window.Object = Object;
  window.isFinite = isFinite; window.parseFloat = parseFloat; window.parseInt = parseInt; window.isNaN = isNaN;
  window.RangeError = RangeError; window.Error = Error; window.TypeError = TypeError; window.Date = Date; window.RegExp = RegExp;
  window.Blob = class { constructor(p, o) { this.parts = p; this.type = (o || {}).type; } };
  window.URL = { createObjectURL: () => 'blob:x', revokeObjectURL() {} };
  const ctx = vm.createContext(window);
  const scripts = [...document.querySelectorAll('script')];
  const loaded = [];
  for (const s of scripts) {
    const src = s.getAttribute('src');
    let code, name;
    if (src) { name = src; const f = path.resolve(pageDir, src); if (!fs.existsSync(f)) { loaded.push({ src, missing: true }); continue; } code = fs.readFileSync(f, 'utf8'); }
    else { name = 'inline'; code = s.textContent; }
    try { vm.runInContext(code, ctx, { filename: name }); loaded.push({ src: name, ok: true }); }
    catch (e) { loaded.push({ src: name, error: String(e && e.message || e) }); }
  }
  return { window, document, errors, loaded };
}

const inputs = JSON.parse(fs.readFileSync(inFile, 'utf8'));
const B = boot();
const { window, document } = B;
const fire = (el, type) => el.dispatchEvent(new window.Event(type, { bubbles: true }));
const out = { page: 'rmst-ma/index.html', scripts: B.loaded, results: [] };
for (const inp of inputs) {
  const ta = document.getElementById('f-data'), sel = document.getElementById('f-method');
  ta.value = inp.text;
  // linkedom's <select>.value is getter-only: select the option as a user would (selected attribute)
  for (const o of sel.querySelectorAll('option')) { if (o.getAttribute('value') === inp.method) o.setAttribute('selected', ''); else o.removeAttribute('selected'); }
  fire(ta, 'input'); fire(sel, 'change');
  const last = window._almLastRMST();
  const rows = [...document.querySelectorAll('#res-body tr')].map(tr => [...tr.querySelectorAll('td')].map(td => td.textContent));
  out.results.push({ id: inp.id, method: inp.method, methodSeen: sel.value, last: last ? JSON.parse(JSON.stringify(last)) : null,
    headline: document.getElementById('headline').textContent, table: rows,
    forestSvg: document.getElementById('forest-host').innerHTML.length > 0 });
}
out.consoleErrors = B.errors;
restoreConsole();
fs.writeFileSync(outFile, JSON.stringify(out, null, 1));
console.log(`captured ${out.results.length} configurations; scripts: ${out.scripts.map(s => s.src + (s.ok ? ':ok' : s.missing ? ':missing' : ':ERR ' + s.error)).join(', ')}; console errors: ${B.errors.length}`);
