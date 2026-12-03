'use strict';
// Loads the page's own scripts in a Node vm context with a minimal simulated document and drives it through its own
// text area and Validate button. No statistics are computed here: every number comes from the page scripts.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

// UI-only scripts that are not loaded (no engine code; listed in README):
const SKIP_SRC = new Set(['../shared/toast.js', '../hub/shared/a11y-landmarks.js']);

function scriptsOf(html) {
  const out = [];
  const re = /<script([^>]*)>([\s\S]*?)<\/script>/gi;
  let m;
  while ((m = re.exec(html))) {
    const src = (m[1].match(/\bsrc\s*=\s*"([^"]+)"/i) || [])[1];
    if (src) out.push({ src }); else out.push({ code: m[2] });
  }
  return out;
}

function makeElement(id) {
  const listeners = {};
  return {
    id, value: '', innerHTML: '', textContent: '', disabled: false, hidden: false, style: {}, dataset: {},
    classList: { add() {}, remove() {}, toggle() {}, contains() { return false; } },
    addEventListener(t, fn) { (listeners[t] = listeners[t] || []).push(fn); }, removeEventListener() {},
    fire(t) { (listeners[t] || []).forEach(fn => fn({ type: t, target: this })); },
    setAttribute() {}, getAttribute() { return null; }, querySelectorAll() { return []; }, querySelector() { return null; },
    appendChild() {}, focus() {}
  };
}

// Strict document: only ids that exist in the page's HTML can be fetched.
function makeDocument(html) {
  const ids = new Set([...html.matchAll(/\bid\s*=\s*"([^"]+)"/g)].map(m => m[1]));
  const els = new Map();
  return {
    readyState: 'complete', body: makeElement('body'), documentElement: makeElement('html'),
    getElementById(id) {
      if (!ids.has(id)) throw new Error('page asked for unknown id ' + id);
      if (!els.has(id)) els.set(id, makeElement(id));
      return els.get(id);
    },
    querySelectorAll() { return []; }, querySelector() { return null; }, addEventListener() {},
    createElement(t) { return makeElement(t); }
  };
}

function loadPage(pageFile) {
  const html = fs.readFileSync(pageFile, 'utf8');
  const document = makeDocument(html);
  const sandbox = {
    document, console, Math, JSON, Number, String, Array, Object, Set, Map, Date, isFinite, parseFloat, parseInt,
    alert() {}, localStorage: { getItem() { return null; }, setItem() {}, removeItem() {} },
    navigator: {}, location: { href: 'file://page' }
  };
  sandbox.window = sandbox; sandbox.globalThis = sandbox; sandbox.self = sandbox;
  const ctx = vm.createContext(sandbox);
  const loaded = [];
  for (const s of scriptsOf(html)) {
    if (s.src) {
      if (SKIP_SRC.has(s.src)) { loaded.push('SKIP ' + s.src); continue; }
      const f = path.resolve(path.dirname(pageFile), s.src);
      if (!fs.existsSync(f)) throw new Error('script not found: ' + f);
      vm.runInContext(fs.readFileSync(f, 'utf8'), ctx, { filename: f });
      loaded.push(path.relative(path.dirname(pageFile), f).split(path.sep).join('/'));
    } else {
      vm.runInContext(s.code, ctx, { filename: 'inline' });
      loaded.push('inline');
    }
  }
  return { ctx, document, loaded };
}

// Rendered strings the page shows for one run.
function display(html) {
  const out = { stats: {}, loo: null, verdict_class: null, message: null };
  for (const m of html.matchAll(/<span class="k">([\s\S]*?)<\/span><span class="v">([\s\S]*?)<\/span>/g)) out.stats[m[1]] = m[2];
  const l = html.match(/Leave-one-out naive R²: ([\s\S]*?) \(k=(\d+)\)/);
  if (l) out.loo = l[1];
  const v = html.match(/class="verdict (\w+)"/);
  if (v) out.verdict_class = v[1];
  if (!v) out.message = html.replace(/<[^>]+>/g, '');
  return out;
}

module.exports = { loadPage, display };
