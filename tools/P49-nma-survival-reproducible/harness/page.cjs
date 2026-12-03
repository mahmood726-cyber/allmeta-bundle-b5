'use strict';
// Loads the page's own scripts (in page order) in a Node vm context with a minimal simulated document.
// No statistics are computed here: every number comes from the page scripts.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

// UI-only script not loaded (no engine code; recorded in README):
const SKIP_SRC = new Set(['../hub/shared/a11y-landmarks.js']);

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

function makeElement(tag, id) {
  const el = {
    tagName: String(tag).toUpperCase(), id, value: '', innerHTML: '', hidden: false, children: [], listeners: {},
    style: {}, dataset: {},
    classList: { add() {}, remove() {}, toggle() {}, contains() { return false; } },
    addEventListener(type, fn) { (el.listeners[type] = el.listeners[type] || []).push(fn); },
    removeEventListener() {}, setAttribute() {}, getAttribute() { return null; },
    querySelectorAll() { return []; }, querySelector() { return null; },
    appendChild(c) { el.children.push(c); return c; }, focus() {}
  };
  let text = '';
  Object.defineProperty(el, 'textContent', {
    get() { return el.children.length ? el.children.map(c => c.textContent).join('') : text; },
    set(v) { text = String(v); el.children = []; }
  });
  return el;
}

// Initial control value as the HTML declares it: <input value="...">, or the selected (else first) <option> of a <select>.
function initialValue(html, id) {
  const m = new RegExp('<(input|select|textarea)\\b[^>]*\\bid\\s*=\\s*"' + id + '"[^>]*>', 'i').exec(html);
  if (!m) return '';
  if (m[1].toLowerCase() === 'input') { const v = /\bvalue\s*=\s*"([^"]*)"/i.exec(m[0]); return v ? v[1] : ''; }
  if (m[1].toLowerCase() === 'select') {
    const body = html.slice(m.index, html.indexOf('</select>', m.index));
    const opts = [...body.matchAll(/<option\b([^>]*)>/gi)];
    const sel = opts.find(o => /\bselected\b/i.test(o[1])) || opts[0];
    const v = sel && /\bvalue\s*=\s*"([^"]*)"/i.exec(sel[1]); return v ? v[1] : '';
  }
  return '';
}

// Strict document: only ids that exist in the page's HTML can be fetched.
function makeDocument(html) {
  const ids = new Set([...html.matchAll(/\bid\s*=\s*"([^"]+)"/g)].map(m => m[1]));
  const els = new Map();
  return {
    readyState: 'complete',
    body: makeElement('body'), documentElement: makeElement('html'),
    getElementById(id) {
      if (!ids.has(id)) throw new Error('page asked for unknown id ' + id);
      if (!els.has(id)) { const el = makeElement('div', id); el.value = initialValue(html, id); els.set(id, el); }
      return els.get(id);
    },
    querySelectorAll() { return []; }, querySelector() { return null; },
    addEventListener() {}, createElement(t) { return makeElement(t); }
  };
}

function loadPage(pageFile) {
  const html = fs.readFileSync(pageFile, 'utf8');
  const document = makeDocument(html);
  const sandbox = {
    document, console, Math, JSON, Number, String, Array, Object, Set, Map, Date, Error, RangeError, isFinite, parseFloat, parseInt,
    navigator: {}, location: { href: 'file://page' }
  };
  sandbox.window = sandbox; sandbox.globalThis = sandbox; sandbox.self = sandbox;
  const ctx = vm.createContext(sandbox);
  const loaded = [];
  for (const s of scriptsOf(html)) {
    if (s.src) {
      if (SKIP_SRC.has(s.src)) { loaded.push('SKIP ' + s.src); continue; }
      const f = path.resolve(path.dirname(pageFile), s.src);
      if (!fs.existsSync(f)) throw new Error('script not found: ' + s.src);
      vm.runInContext(fs.readFileSync(f, 'utf8'), ctx, { filename: s.src });
      loaded.push(s.src);
    } else {
      vm.runInContext(s.code, ctx, { filename: 'inline' });
      loaded.push('inline');
    }
  }
  return { ctx, document, loaded };
}

module.exports = { loadPage };
