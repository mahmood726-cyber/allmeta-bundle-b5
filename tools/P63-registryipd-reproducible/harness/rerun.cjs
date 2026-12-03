// Gate 3 re-runs: execute the repository's own validation scripts (unchanged, pinned snapshot) on the rebuilt
// non-cBioPortal data and keep their outputs for comparison with the committed result files.
//   node harness/rerun.cjs <upstream_dir> <data_dir> <out_dir> [script ...]
'use strict';
const fs = require('fs'), path = require('path'), cp = require('child_process');
const [UP, DATA, OUT, ...only] = process.argv.slice(2);
const up = path.resolve(UP), data = path.resolve(DATA), out = path.resolve(OUT);
fs.mkdirSync(out, { recursive: true });
const GS = path.join(up, 'validate', 'goldstandard.js');
const SPLICE = path.resolve(__dirname, 'splice.cjs');
const JOBS = require('./rerun_jobs.json');
const env = Object.assign({}, process.env, { P63_GS: GS });
const log = [];
for (const [name, file] of JOBS) {
  if (only.length && !only.includes(name)) continue;
  const t0 = Date.now();
  let r;
  if (name === 'goldstandard') {
    // goldstandard.js runs `CONFIGS.map(c => run(c, 8))` and writes its file only when it is the main module;
    // the same statements are executed here on the spliced CONFIGS.
    const code = 'require(' + JSON.stringify(SPLICE) + '); const G = require(' + JSON.stringify(GS) + ');' +
      "require('fs').writeFileSync(require('path').join(G.dir, 'goldstandard_results.json'), JSON.stringify(G.CONFIGS.map(c => G.run(c, 8)), null, 2));";
    r = cp.spawnSync(process.execPath, ['-e', code, '_', data], { env, encoding: 'utf8', maxBuffer: 1 << 28 });   // node -e: argv[2] is the second extra argument
  } else {
    r = cp.spawnSync(process.execPath, ['-r', SPLICE, path.join(up, 'validate', name + '.js'), data], { env, encoding: 'utf8', maxBuffer: 1 << 28 });
  }
  const ok = r.status === 0 && fs.existsSync(path.join(data, file));
  if (ok) fs.copyFileSync(path.join(data, file), path.join(out, file));
  fs.writeFileSync(path.join(out, name + '.log'), (r.stdout || '') + '\n--- stderr ---\n' + (r.stderr || ''));
  log.push({ script: name, exit: r.status, seconds: (Date.now() - t0) / 1000, output: ok ? file : null });
  console.log(name + ': exit ' + r.status + ' in ' + ((Date.now() - t0) / 1000).toFixed(0) + ' s' + (ok ? '' : ' (no output)'));
}
fs.writeFileSync(path.join(out, 'rerun_log.json'), JSON.stringify(log, null, 1));
