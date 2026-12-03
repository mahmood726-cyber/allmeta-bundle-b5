// Load a registry-ipd web page the way the browser does: read the page HTML, take its <script> elements in document
// order (external src files read relative to the page, inline blocks as written) and evaluate the scripts that the
// page loads before its UI code (the engine and the examples) in one vm context whose global is window/self.
// Returns { RIPD, EXAMPLES, scripts } where scripts lists what was evaluated (for the log).
'use strict';
const fs = require('fs');
const path = require('path');
const vm = require('vm');

function loadPage(pageFile) {
  const html = fs.readFileSync(pageFile, 'utf8');
  const dir = path.dirname(pageFile);
  const re = /<script(\s[^>]*)?>([\s\S]*?)<\/script>/g;
  const scripts = [];
  let m;
  while ((m = re.exec(html)) !== null) {
    const attrs = m[1] || '';
    const src = /\bsrc\s*=\s*"([^"]+)"/.exec(attrs);
    if (src) scripts.push({ kind: 'src', name: src[1], code: fs.readFileSync(path.join(dir, src[1]), 'utf8') });
    else scripts.push({ kind: 'inline', name: 'inline#' + scripts.length, code: m[2] });
  }
  const win = { console };
  win.window = win; win.self = win; win.globalThis = win;
  const ctx = vm.createContext(win);
  const used = [];
  for (const s of scripts) {
    // The engine is the script that registers RIPD; the examples script registers RIPD_EXAMPLES. UI scripts
    // (DOM rendering, event handlers) are not needed to call the engine and are not evaluated.
    const isEngine = /root\.RIPD\s*=\s*factory\(\)/.test(s.code);
    const isExamples = /window\.RIPD_EXAMPLES\s*=/.test(s.code);
    if (!isEngine && !isExamples) continue;
    vm.runInContext(s.code, ctx, { filename: s.name });
    used.push({ kind: s.kind, name: s.name, bytes: Buffer.byteLength(s.code, 'utf8'), role: isEngine ? 'engine' : 'examples' });
  }
  if (!win.RIPD) throw new Error('page did not register window.RIPD: ' + pageFile);
  return { RIPD: win.RIPD, EXAMPLES: win.RIPD_EXAMPLES || null, scripts: used };
}
module.exports = { loadPage };
