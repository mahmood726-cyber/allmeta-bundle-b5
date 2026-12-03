'use strict';
// node harness/run_mc.cjs <appDir> <mc_rows.json> <out.json>
// Calls the engine the page loads (window.AlmNmaSurvivalNPH.fit after a page load) on each replicate, FE, at each cc.
const fs = require('node:fs');
const path = require('node:path');
const { loadPage } = require('./page.cjs');
const [appDir, inFile, outFile] = process.argv.slice(2);
const mc = JSON.parse(fs.readFileSync(inFile, 'utf8'));
const pg = loadPage(path.join(appDir, 'nma-survival-nph', 'index.html'));
const results = {};
for (const cc of mc.cc) {
  results[String(cc)] = mc.reps.map(rows => {
    const r = pg.ctx.AlmNmaSurvivalNPH.fit(rows, { model: 'fe', cc });
    return { intervals: r.intervals, warnings: r.warnings };
  });
}
fs.writeFileSync(outFile, JSON.stringify({ node: process.version, results }) + '\n');
console.log('mc: ' + mc.reps.length + ' replicates x ' + mc.cc.length + ' cc');
