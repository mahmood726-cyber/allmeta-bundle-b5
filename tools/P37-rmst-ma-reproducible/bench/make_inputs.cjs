// Build the page inputs, the R fit sets and the configuration ledger from corpus.json (PREREG.md sections 3 and 5).
//   node make_inputs.cjs <corpus.json> <outdir>
// Numbers travel as the %.17g strings written by R, so parseFloat in the page recovers R's doubles exactly.
'use strict';
const fs = require('fs'), path = require('path');
const [corpusFile, outDir] = process.argv.slice(2);
const C = JSON.parse(fs.readFileSync(corpusFile, 'utf8'));
const METHODS = ['REML', 'PM', 'DL', 'FE'];
const A = [], Bin = [], fitsets = [], configs = [];
const fit = (id, rows) => { if (!fitsets.find(f => f.id === id)) fitsets.push({ id, labels: rows.map(r => r.label), yi: rows.map(r => r.diff), sei: rows.map(r => r.se) }); return id; };
const textA = rows => rows.map(r => `${r.label}, ${r.diff}, ${r.se}`).join('\n');
const csvDiff = (rows, tau) => 'study,rmst_diff,se_diff,tau\n' + rows.map(r => `${r.label},${r.diff},${r.se},${r.tau || tau}`).join('\n');
const csvArm = (rows, tau) => 'study,rmst1,se1,rmst2,se2,tau\n' + rows.map(r => `${r.label},${r.rmst1},${r.se1},${r.rmst0},${r.se0},${tau}`).join('\n');
function addA(id, text, expect) { for (const m of METHODS) { A.push({ id: `${id}|${m}`, method: m, text }); configs.push({ scope: 'A', id: `${id}|${m}`, method: m, ...expect }); } }
function addB(id, csv, expect) { Bin.push({ id, csv }); configs.push({ scope: 'B', id, ...expect }); }

for (const inp of C.inputs) {
  if (inp.k !== inp.trials.length) throw Error('corpus k mismatch ' + inp.id);
  if (inp.k < 2) { // not poolable: both pages must refuse
    addA(inp.id, textA(inp.trials), { kind: 'refusal' }); addB(`${inp.id}|twoarm`, csvArm(inp.trials, inp.tau), { kind: 'refusal' }); continue; }
  const fs_ = fit(inp.id, inp.trials);
  addA(inp.id, textA(inp.trials), { kind: 'corpus', fitset: fs_, tau: inp.tau, unit: inp.unit });
  addB(`${inp.id}|diff`, csvDiff(inp.trials, inp.tau), { kind: 'corpus', mode: 'diff', fitset: fs_, tau: inp.tau, unit: inp.unit });
  addB(`${inp.id}|twoarm`, csvArm(inp.trials, inp.tau), { kind: 'corpus', mode: 'twoarm', fitset: fs_, tau: inp.tau, unit: inp.unit, arms: inp.trials });
}
// Probes
const ex = C.example.trials;
addA('P3-k1', textA(ex), { kind: 'refusal' });
addB('P3-k1|twoarm', csvArm(ex, C.example.tau), { kind: 'refusal' });
const base = C.inputs.find(i => i.id === 'veteran@tau1'); const bt = base.trials;
const rest = bt.slice(1); fit('veteran@tau1-minus-row1', rest);
const junk = [['P4-junk-suffix', `${bt[0].label}, ${bt[0].diff}abc, ${bt[0].se}`], ['P4-junk-exp', `${bt[0].label}, ${bt[0].diff}, ${bt[0].se}e`],
  ['P4-junk-doubleminus', `${bt[0].label}, --${bt[0].diff}, ${bt[0].se}`]];
for (const [id, bad] of junk) addA(id, [bad, textA(rest)].join('\n'), { kind: 'probe', fitset: 'veteran@tau1-minus-row1' });
const restCsv = rest.map(r => `${r.label},${r.diff},${r.se},${base.tau}`).join('\n');
for (const [id, bad] of [['P4-junk-suffix', `${bt[0].label},${bt[0].diff}abc,${bt[0].se}`], ['P4-junk-exp', `${bt[0].label},${bt[0].diff},${bt[0].se}e`],
  ['P4-junk-doubleminus', `${bt[0].label},--${bt[0].diff},${bt[0].se}`]])
  addB(`${id}|diff`, `study,rmst_diff,se_diff,tau\n${bad},${base.tau}\n${restCsv}`, { kind: 'probe', fitset: 'veteran@tau1-minus-row1' });
addA('P5-bad-se-missing', [textA(bt), 'zero SE, 1.5, 0', 'negative SE, 1.5, -0.3', 'two fields, 1.5'].join('\n'), { kind: 'probe', fitset: 'veteran@tau1' });
addB('P5-bad-se-missing|diff', csvDiff(bt, base.tau) + `\nzero SE,1.5,0,${base.tau}\nnegative SE,1.5,-0.3,${base.tau}\ntwo fields,1.5,,${base.tau}`, { kind: 'probe', fitset: 'veteran@tau1' });
const ident = [{ label: 'same 1', diff: '5', se: '1' }, { label: 'same 2', diff: '5', se: '2' }, { label: 'same 3', diff: '5', se: '3' }];
fit('P6-identical', ident);
addA('P6-identical', textA(ident), { kind: 'probe', fitset: 'P6-identical' });
addB('P6-identical|diff', csvDiff(ident, '12'), { kind: 'probe', fitset: 'P6-identical' });
const b2 = C.inputs.find(i => i.id === 'veteran@tau2');
const mixed = bt.map(r => ({ ...r, label: r.label + ' @' + base.tau, tau: base.tau })).concat(b2.trials.map(r => ({ ...r, label: r.label + ' @' + b2.tau, tau: b2.tau })));
addB('P7-mixed-horizons|diff', csvDiff(mixed), { kind: 'mixed', groups: { [base.tau]: 'veteran@tau1', [b2.tau]: 'veteran@tau2' } });
configs.push({ scope: 'A', id: 'P7-mixed-horizons', kind: 'not-applicable', note: 'rmst-ma has no horizon field' });
// Worked example (PREREG A1): extra configurations, reported separately (ids WE-*)
const weFile = path.join(path.dirname(corpusFile), 'worked_example.json');
if (fs.existsSync(weFile)) for (const we of JSON.parse(fs.readFileSync(weFile, 'utf8'))) {
  const fs_ = fit(we.id, we.trials);
  addA(we.id, textA(we.trials), { kind: 'corpus', fitset: fs_, tau: we.tau, unit: we.unit, worked: true });
  addB(`${we.id}|diff`, csvDiff(we.trials, we.tau), { kind: 'corpus', mode: 'diff', fitset: fs_, tau: we.tau, unit: we.unit, worked: true });
}
fs.mkdirSync(outDir, { recursive: true });
for (const [f, v] of [['inputs_a.json', A], ['inputs_b.json', Bin], ['fitsets.json', fitsets], ['configs.json', configs]]) fs.writeFileSync(path.join(outDir, f), JSON.stringify(v, null, 1));
console.log(`inputs: scope A ${A.length}, scope B ${Bin.length}; fit sets ${fitsets.length}; ledger entries ${configs.length}`);
