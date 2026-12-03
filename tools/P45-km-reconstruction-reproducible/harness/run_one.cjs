'use strict';
// node harness/run_one.cjs <app-dir> <in.json> <out.json>
// in.json: [{id, curve_txt, risk_txt, tot_events_txt}]; runs the page's own run() per entry (fresh page each),
// writes [{id, refused, error, time:[], event:[]}].  No statistics computed here.
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const { loadPage } = require('./page.cjs');
const [appDir, inFile, outFile] = process.argv.slice(2);
const pageFile = path.join(appDir, 'allmeta', 'km-reconstructor', 'index.html');
const out = JSON.parse(fs.readFileSync(inFile, 'utf8')).map(c => {
  const P = loadPage(pageFile);
  P.document.getElementById('curve').value = c.curve_txt;
  P.document.getElementById('risk').value = c.risk_txt;
  P.document.getElementById('tot-events').value = c.tot_events_txt || '';
  try {
    vm.runInContext('run()', P.ctx);
    const last = vm.runInContext('_lastKM', P.ctx), ipd = vm.runInContext('IPD', P.ctx) || [];
    if (!last || last.refused) return { id: c.id, refused: true, error: last && last.error };
    return { id: c.id, refused: false, time: ipd.map(r => r.time), event: ipd.map(r => r.event) };
  } catch (e) { return { id: c.id, refused: true, error: e.message }; }
});
fs.writeFileSync(outFile, JSON.stringify(out) + '\n');
console.log('run_one: ' + out.length + ' reconstructions from ' + path.relative(process.cwd(), pageFile).split(path.sep).join('/'));
