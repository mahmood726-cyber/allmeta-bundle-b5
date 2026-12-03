'use strict';
// Descriptive Monte Carlo (PREREG section 6, not gated): truth recovery of the page engine's naive and adjusted R^2.
// node harness/montecarlo.cjs <app variant dir> <out.csv> [reps]
// Data model as in R/build_corpus.R section A; PRNG xoshiro128** seeded by splitmix32(52053), normals by Box-Muller.
const fs = require('node:fs');
const path = require('node:path');
const { loadPage } = require('./page.cjs');

const [variantDir, outFile, repsArg] = process.argv.slice(2);
const REPS = Number(repsArg || 1000);
const { ctx } = loadPage(path.join(variantDir, 'allmeta', 'surrogate-validation', 'index.html'));
const engine = ctx.window.AlmSurrogate;

let st = (() => { let x = 52053 >>> 0; const out = [];
  for (let i = 0; i < 4; i++) { x = (x + 0x9e3779b9) >>> 0; let z = x; z = Math.imul(z ^ (z >>> 16), 0x85ebca6b) >>> 0;
    z = Math.imul(z ^ (z >>> 13), 0xc2b2ae35) >>> 0; out.push((z ^ (z >>> 16)) >>> 0); } return out; })();
function rotl(v, k) { return ((v << k) | (v >>> (32 - k))) >>> 0; }
function next() { const r = Math.imul(rotl(Math.imul(st[1], 5) >>> 0, 7), 9) >>> 0, t = (st[1] << 9) >>> 0;
  st[2] ^= st[0]; st[3] ^= st[1]; st[1] ^= st[2]; st[0] ^= st[3]; st[2] ^= t; st[3] = rotl(st[3], 11); return r; }
function unif() { return (next() + 0.5) / 4294967296; }
function rnorm() { return Math.sqrt(-2 * Math.log(unif())) * Math.cos(2 * Math.PI * unif()); }

function simSet(k, R2, sepat, rho) {
  const r = Math.sqrt(R2), pairs = [];
  for (let i = 0; i < k; i++) {
    const z1 = rnorm(), z2 = rnorm();
    const a = -0.30 + 0.25 * z1, b = -0.15 + 0.20 * (r * z1 + Math.sqrt(1 - r * r) * z2);
    const se = sepat === 'hom' ? 0.10 : Math.exp(Math.log(0.03) + unif() * (Math.log(0.30) - Math.log(0.03)));
    const u1 = rnorm(), u2 = rnorm();
    pairs.push({ label: 'T' + i, s: a + se * u1, f: b + se * (rho * u1 + Math.sqrt(1 - rho * rho) * u2), seF: se });
  }
  return pairs;
}
const rows = ['R2_true,k,se_pattern,rho_w,reps,mean_naive_r2,mean_adjusted_r2_when_reported,adjusted_refused_rate,adjusted_clipped_at_1_rate'];
for (const R2 of [0.9, 0.5, 0]) for (const k of [5, 30]) for (const sepat of ['hom', 'het']) for (const rho of [0, 0.6]) {
  let sn = 0, nn = 0, sa = 0, na = 0, ref = 0, clip = 0;
  for (let rep = 0; rep < REPS; rep++) {
    const r = engine.analyze({ pairs: simSet(k, R2, sepat, rho) });
    if (r.r2_naive != null) { sn += r.r2_naive; nn++; }
    if (r.r2_adj != null) { sa += r.r2_adj; na++; if (r.r2_adj === 1) clip++; } else ref++;
  }
  rows.push([R2, k, sepat, rho, REPS, (sn / nn).toFixed(4), na ? (sa / na).toFixed(4) : 'NA', (ref / REPS).toFixed(4), (clip / REPS).toFixed(4)].join(','));
}
fs.writeFileSync(outFile, rows.join('\n') + '\n');
console.log(rows.join('\n'));
