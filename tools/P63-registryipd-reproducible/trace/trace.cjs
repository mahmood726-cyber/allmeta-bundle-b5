// PAPER.md trace (Gate 3).  node trace/trace.cjs <archive_root> <out.csv>
// For each claim in trace/claims.csv: derive the value from the committed repository result it cites (upstream/),
// with the repository's own aggregation where one exists (validate/evidence_summary.js: fold = exp(HR_logerr),
// median = sorted[n >> 1], "within 20%" = fold < 1.2, ">=100/arm" = n_exp >= 100 and n_ctl >= 100), and class it
// (PREREG Gate 3): R re-computed (every input row re-computed and reproduced in results/gate3-rerun.csv),
// C matches a committed result only, W wrong, U unsupported.  Displayed values are compared after half-up decimal
// rounding of the derived value to the displayed digits.
'use strict';
const fs = require('fs'), path = require('path');
const ROOT = process.argv[2] || '.', OUT = process.argv[3] || 'results/trace.csv';
const UP = path.join(ROOT, 'upstream');
const J = (f) => JSON.parse(fs.readFileSync(path.join(UP, f), 'utf8'));
const rnd = (x, d) => d >= 0 ? Number(Math.round(Number(x + 'e' + d)) + 'e-' + d) : Math.round(x / Math.pow(10, -d)) * Math.pow(10, -d);
const fx = (x, d) => rnd(x, d).toFixed(d);
const med = (xs) => { const s = xs.slice().sort((a, b) => a - b); return s.length ? s[s.length >> 1] : null; };
const gs = J('realipd/goldstandard_results.json').filter(r => r && !r.error);
const big = gs.filter(r => r.n_exp >= 100 && r.n_ctl >= 100);
const tcga = gs.filter(r => r.ds.startsWith('cbio_'));
const foldCO = (r) => Math.exp(r.curve_only.HR_logerr), foldCI = (r) => Math.exp(r.censoring_informed.HR_logerr);
const w20 = (set, f) => set.filter(r => f(r) < 1.2).length + '/' + set.length;
const byds = Object.fromEntries(gs.map(r => [r.ds, r]));
// re-run evidence
const rr = fs.existsSync(path.join(ROOT, 'results/gate3-rerun.csv'))
  ? fs.readFileSync(path.join(ROOT, 'results/gate3-rerun.csv'), 'utf8').trim().split(/\r?\n/).slice(1).map(l => l.split(',')) : [];
const reproduced = (script, keys) => keys.length > 0 && keys.every(k => rr.some(r => r[0] === script && r[1] === k && r[2] === 'REPRODUCED'));
const reproducedField = (script, field) => { const c = J('realipd/goldstandard_cr_results.json'); return crR && c.every(r => { const x = crR.find(q => q.arm === r.arm); return x && x[field] === r[field]; }); };
const cls = (ok, recomputed) => ok ? (recomputed ? 'R' : 'C') : 'W';
const RRD = path.join(ROOT, 'results', 'rerun');
const RJ = (f) => fs.existsSync(path.join(RRD, f)) ? JSON.parse(fs.readFileSync(path.join(RRD, f), 'utf8')) : null;
const crR = RJ('goldstandard_cr_results.json'), saR = RJ('sensitivity_anchors.json'), hhR = RJ('headtohead_results.json');

const T = {};   // id -> () => [derived, ok, recomputed, note]
const census = J('realipd/census_full_aact.json');
T.C01 = () => [census.universe_trials_with_results, census.universe_trials_with_results === 76067, false, ''];
T.C02 = () => [census.structured_number_at_risk_rows, census.structured_number_at_risk_rows === 0, false, ''];
T.C03 = () => { const lo = census.tierA_strict_kaplan_survival_pfs_efs, cc = J('realipd/coverage_census.json').summary.universe_trials;
  const a = fx(100 * lo / census.universe_trials_with_results, 1), b = fx(100 * cc / census.universe_trials_with_results, 1);
  return [`${lo}-${cc} (${a}-${b}%)`, lo === 288 && a === '0.4' && b === '0.8' && rnd(cc, -2) === 600, false, 'upper end = 605 harvested trials (coverage_census.json); census broad count is 514'] };
T.C04 = () => [big.length, big.length === 28, false, `${big.length} datasets have >=100 per arm (section 4 of PAPER.md also says 29)`];
T.C05 = () => [gs.length, gs.length === 51, false, 'diabetic and retinopathy are the same DRS data with identical result rows, so 50 distinct datasets'];
T.C06 = () => { const a = gs.filter(r => r.ds.startsWith('cbio_')).length, b = gs.filter(r => r.ds.startsWith('cbio2_')).length; return [`${a} + ${b}`, a === 14 && b === 6, false, ''] };
T.C07 = () => { const m = med(big.map(foldCO)); return [fx(m, 2), fx(m, 2) === '1.15', false, `n=${big.length}`] };
T.C08 = () => { const s = big.filter(r => !r.ds.startsWith('cbio_')); const m = med(s.map(foldCO)); return [fx(m, 2) + ` (n=${s.length}, excluded ${big.length - s.length})`, fx(m, 2) === '1.12' && big.length - s.length === 8, false, ''] };
T.C09 = () => { const xs = big.map(r => r.curve_only.median_exp_pcterr).filter(x => x != null); const m = med(xs); return [`${m}% (n=${xs.length})`, fx(m, 0) === '3', false, 'median of curve_only.median_exp_pcterr, >=100/arm'] };
T.C10 = () => { const xs = big.filter(r => r.true_RMST_diff).map(r => 100 * Math.abs(r.curve_only.RMSTdiff - r.true_RMST_diff) / Math.abs(r.true_RMST_diff)); const m = med(xs);
  return [`${fx(m, 1)}% (RMST-difference error)`, null, false, 'goldstandard rows hold only the RMST DIFFERENCE; no per-arm RMST error is committed for the gold standard'] };
T.C11 = () => { const a = med(tcga.map(foldCO)), b = med(tcga.map(foldCI)); return [`${fx(a, 2)} -> ${fx(b, 2)} (n=${tcga.length})`, fx(a, 2) === '1.56' && fx(b, 2) === '1.05', false, ''] };
T.C12 = () => { const s = tcga.filter(r => r.n_exp >= 100 && r.n_ctl >= 100); return [`${s.length} cohorts, ${w20(s, foldCI)} within 20%`, s.length === 8 && s.every(r => foldCI(r) < 1.2), false, ''] };
T.C13 = () => { const m = med(big.map(foldCI)); return [`${fx(m, 2)} (${w20(big, foldCI)})`, fx(m, 2) === '1.04' && w20(big, foldCI) === '28/29', false, ''] };
const unc = J('realipd/goldstandard_uncertainty.json');
T.C14 = () => [unc.true_HR_in_95pct_credible_interval, unc.true_HR_in_95pct_credible_interval === '28/29 (97%)', false, ''];
T.C15 = () => [unc.median_CI_width_fold, fx(unc.median_CI_width_fold, 1) === '2.3', false, ''];
T.C16 = () => { const miss = unc.per_dataset.filter(r => !r.covered).map(r => r.ds); return [miss.join(' '), miss.length === 1 && miss[0] === 'bfeed', false, 'bfeed row re-computed and reproduced; 12 of the 29 rows are cBioPortal'] };
const cr = J('realipd/goldstandard_cr_results.json');
const crA = cr.filter(r => /AIDS/.test(r.arm));
T.C17 = () => { const v = crA.map(r => r.naive_overestimates_by_pp); const rv = crR ? crR.filter(r => /AIDS/.test(r.arm)).map(r => r.naive_overestimates_by_pp) : [];
  const ok = rv.length ? rv.some(x => fx(x, 0) === '16') : v.some(x => fx(x, 0) === '16');
  return [`committed ${v.join('/')} pp; re-run ${rv.join('/')} pp`, ok, rv.length > 0 && reproducedField('goldstandard_cr', 'naive_overestimates_by_pp'), ''] };
T.C18 = () => { const v = crA.map(r => 100 * r.recon_AJ_CIF_max_abs_err_vs_true); const rv = crR ? crR.filter(r => /AIDS/.test(r.arm)).map(r => 100 * r.recon_AJ_CIF_max_abs_err_vs_true) : [];
  const disp = (x) => rnd(x, 0) <= 6;   // 'within 6 pp'
  return [`committed ${v.map(x => fx(x, 1)).join('/')} pp; re-run ${rv.map(x => fx(x, 1)).join('/')} pp`, rv.length ? rv.every(disp) : v.every(disp), rv.length > 0,
    'max abs CIF error; the committed file is not reproduced by the pinned script (re-run 3.4 pp, still within 6 pp)'] };
const sa = J('realipd/sensitivity_anchors.json');
T.C19 = () => { const v = [3, 5, 12].map(k => fx(sa.by_K[k].HR_foldErr_median, 2)); const rv = saR ? [3, 5, 12].map(k => fx(saR.by_K[k].HR_foldErr_median, 2)) : null;
  return [`committed ${v.join('/')} (${sa.n_datasets} datasets); re-run ${rv ? rv.join('/') : '-'} (${saR ? saR.n_datasets : '-'} datasets)`, rv ? rv.join('/') === '1.40/1.15/1.08' : v.join('/') === '1.40/1.15/1.08', !!rv,
    'committed file used 14 datasets; the pinned goldstandard configurations give 17 qualifying non-cBioPortal datasets (VALIDATION.md says 7)'] };
T.C20 = () => { const v = byds.veteran; return [`veteran n=${v.n_exp + v.n_ctl}, curve-only fold ${fx(foldCO(v), 2)}`, v.n_exp + v.n_ctl === 137, reproduced('goldstandard', ['veteran']), 'the only N=137 dataset; a single case'] };
const cpv = J('realipd/cohort_pubmed_validation.json').summary;
T.C21 = () => [cpv.HR.recon_vs_published_median_fold, fx(cpv.HR.recon_vs_published_median_fold, 2) === '1.10', false, ''];
T.C22 = () => [cpv.HR.recon_within_published_95CI, cpv.HR.recon_within_published_95CI === '17/20', false, ''];
T.C23 = () => [cpv.of_which_no_registry_HR, cpv.of_which_no_registry_HR === 12, false, ''];
const cuv = J('realipd/cohort_uncertainty_validation.json').summary;
T.C24 = () => [cuv.published_HR_in_reconstructed_95CI, cuv.published_HR_in_reconstructed_95CI === '17/20', false, ''];
T.C25 = () => { const [a, b] = cpv.HR.registry_vs_published_agree.split('/').map(Number); return [`${a}/${b} = ${fx(100 * a / b, 0)}%`, fx(100 * a / b, 0) === '80', false, 'the only committed registry-vs-published agreement figure'] };
const ma = J('realipd/ipd_meta_fidelity_results.json').summary;
T.C26 = () => [`fold ${ma.pooled_HR_fold_diff}`, fx(100 * (ma.pooled_HR_fold_diff - 1), 0) === '6', false, 'all 14 cohorts are cBioPortal/TCGA'];
T.C27 = () => [`${ma.true_IPD.tau2} -> ${ma.reconstructed_QP.tau2}`, fx(ma.true_IPD.tau2, 2) === '0.15' && fx(ma.reconstructed_QP.tau2, 2) === '0.20', false, ''];
T.C28 = () => [census.tierA_strict_kaplan_survival_pfs_efs, census.tierA_strict_kaplan_survival_pfs_efs === 288, false, ''];
T.C29 = () => { const cc = J('realipd/coverage_census.json').summary.universe_trials; return [`${census.tierA_broad_harvester_surv_re}-${cc}`, census.tierA_broad_harvester_surv_re === 514 && cc === 605, false, '605 = harvested cohort (coverage_census.json)'] };
T.C30 = () => [census.tierB_median_plus_hr, census.tierB_median_plus_hr === 3263, false, ''];
T.C31 = () => [`${census.validation_grade_curve_and_hr_strict}-${census.validation_grade_curve_and_hr_broad}`, census.validation_grade_curve_and_hr_strict === 77 && census.validation_grade_curve_and_hr_broad === 112, false, ''];
T.C32 = () => [census.pct_of_curve_trials_also_posting_hr.broad, census.pct_of_curve_trials_also_posting_hr.broad === 21.8, false, ''];
const gx = J('realipd/gallery_expanded.json').summary;
T.C33 = () => [gx.scored_against_registry_HR, gx.scored_against_registry_HR === 57, false, ''];
T.C34 = () => [gx.all_scored.in_registry_CI, gx.all_scored.in_registry_CI === '47/57' && fx(100 * 47 / 57, 0) === '82', false, ''];
T.C35 = () => [gx.by_source.curve.in_registry_CI, gx.by_source.curve.in_registry_CI === '24/25', false, ''];
T.C36 = () => { const h = census.anchor_density_hist_broad; const ks = Object.keys(h); const n = ks.reduce((a, k) => a + h[k], 0);
  let c = 0, m = null; for (const k of ks) { c += h[k]; if (m == null && c >= n / 2) m = k; } return [`median K = ${m} (n=${n})`, m === '3' || m === '4', false, ''] };
T.C37 = () => { const b = census.reliability_bands_broad; const n = b.reliable_K_ge_6 + b.borderline_K_eq_5 + b.weak_K_3_to_4;
  return [`K>=6: ${b.reliable_K_ge_6}/${n} = ${fx(100 * b.reliable_K_ge_6 / n, 0)}%; K>=5: ${fx(100 * (b.reliable_K_ge_6 + b.borderline_K_eq_5) / n, 0)}%`, fx(100 * b.reliable_K_ge_6 / n, 0) === '34', false, '34% is the K>=6 share; K>=5 would be 45%'] };
const tq = J('realipd/titman_qp_results.json').summary;
T.C38 = () => [`all ${tq.all.censinf.median_fold} -> ${tq.all.qp.median_fold}; >=100/arm ${tq.big.censinf.median_fold} -> ${tq.big.qp.median_fold}`,
  ['all', 'big'].some(k => fx(tq[k].censinf.median_fold, 2) === '1.15' && fx(tq[k].qp.median_fold, 2) === '1.05'), false, 'neither set gives 1.05 for the QP'];
T.C39 = () => { const src = fs.readFileSync(path.join(UP, 'src/engine.js'), 'utf8'); const ids = [...new Set((src.match(/\bC[0-9]+_[a-z]+/g) || []))]; return [`${ids.length} checks: ${ids.join(' ')}`, ids.length === 9, true, 'counted in the pinned engine source'] };
T.C40 = () => { const g = J('realipd/gallery_results.json').summary; return [`${g.with_registry_HR} trials, median fold ${g.median_fold_vs_registry_HR}; CI coverage not committed`, null, false, '83->94% in registry CI is not in any committed result file'] };
T.C41 = () => [null, null, false, 'computed by the worked example (results/worked_example.json)'];
T.C42 = () => [`${cpv.HR.recon_vs_published_median_fold}; ${cpv.HR.recon_within_published_95CI}`, fx(cpv.HR.recon_vs_published_median_fold, 2) === '1.10' && cpv.HR.recon_within_published_95CI === '17/20' && fx(85, 0) === fx(100 * 17 / 20, 0), false, ''];
const pmm = J('realipd/pubmed_median_validation.json');
T.C43 = () => { const os = pmm.rows.filter(r => ['NCT00861614', 'NCT01335399'].includes(r.nct)).flatMap(r => r.arm_folds);
  return [`all ${pmm.summary.median_arm_fold}; best two trials ${fx(100 * (med(os) - 1), 1)}%`, fx(100 * (pmm.summary.median_arm_fold - 1), 0) === '7', false, 'which trials are "OS and clean-PFS" is not recorded in the result file; the ~3% part is not traceable'] };
T.C44 = () => [`${cuv.published_HR_in_reconstructed_95CI} vs ${unc.true_HR_in_95pct_credible_interval}`, cuv.published_HR_in_reconstructed_95CI === '17/20' && unc.true_HR_in_95pct_credible_interval.startsWith('28/29'), false, ''];
T.C45 = T.C25;
T.C46 = () => [big.length, big.length === 29, false, ''];
T.C47 = () => { const m = med(big.map(foldCO)); return [`${fx(m, 2)} (${w20(big, foldCO)})`, fx(m, 2) === '1.15' && w20(big, foldCO) === '15/25', false, ''] };
T.C48 = () => { const s = big.filter(r => !r.ds.startsWith('cbio')); const m = med(s.map(foldCO)); return [`${fx(m, 2)} (${w20(s, foldCO)}) excluding all cBioPortal; ` + (() => { const s2 = big.filter(r => !r.ds.startsWith('cbio_')); return `${fx(med(s2.map(foldCO)), 2)} (${w20(s2, foldCO)}) excluding TCGA only` })(),
  (fx(m, 2) === '1.12' && w20(s, foldCO) === '13/17') || (() => { const s2 = big.filter(r => !r.ds.startsWith('cbio_')); return fx(med(s2.map(foldCO)), 2) === '1.12' && w20(s2, foldCO) === '13/17' })(), false, ''] };
T.C49 = () => { const n = byds.nwtco, m = byds.melanoma, l = byds.cbio_luad;
  const ok = fx(n.true_HR, 1) === '5.1' && fx(n.curve_only.HR, 1) === '5.2' && fx(m.true_HR, 1) === '4.4' && fx(m.curve_only.HR, 1) === '4.0' && fx(l.true_HR, 2) === '2.65' && fx(l.curve_only.HR, 2) === '2.67';
  return [`nwtco ${n.true_HR}->${n.curve_only.HR}; melanoma ${m.true_HR}->${m.curve_only.HR}; luad ${l.true_HR}->${l.curve_only.HR} (censoring-informed ${l.censoring_informed.HR})`, ok, false, 'TCGA-LUAD 2.67 is the censoring-informed value; curve-only is 2.70'] };
T.C50 = () => { const g = byds.gehan; return [`${g.true_HR}->${g.curve_only.HR}`, fx(g.true_HR, 2) === '0.22' && fx(g.curve_only.HR, 2) === '0.20', reproduced('goldstandard', ['gehan']), ''] };
T.C51 = () => { const c = byds.cbio_coadread, a = med(tcga.map(foldCO)), b = med(tcga.map(foldCI));
  return [`${fx(a, 2)} -> ${fx(b, 2)}; ${c.true_HR} -> ${c.curve_only.HR} -> ${c.censoring_informed.HR}`, fx(a, 2) === '1.56' && fx(b, 2) === '1.05' && fx(c.true_HR, 2) === '3.11' && fx(c.curve_only.HR, 2) === '1.70' && fx(c.censoring_informed.HR, 2) === '3.28', false, ''] };
T.C52 = () => { const b = byds.bfeed; const worst = gs.slice().sort((x, y) => foldCO(y) - foldCO(x))[0]; const worstBig = big.slice().sort((x, y) => foldCO(y) - foldCO(x))[0];
  return [`bfeed ${fx(foldCO(b), 2)}; largest curve-only fold: ${worst.ds} ${fx(foldCO(worst), 2)} (>=100/arm: ${worstBig.ds} ${fx(foldCO(worstBig), 2)})`, fx(foldCO(b), 2) === '1.75' && worst.ds === 'bfeed', false, '"worst case overall" is not bfeed'] };
const cal = J('realipd/uncertainty_calibration_results.json').summary.calibration;
T.C53 = () => { const e = cal.map(c => fx(c.empirical, 0)).join('/'); return [`${unc.true_HR_in_95pct_credible_interval}; width ${unc.median_CI_width_fold}; ${e}`, unc.true_HR_in_95pct_credible_interval === '28/29 (97%)' && fx(unc.median_CI_width_fold, 1) === '2.3' && e === '83/90/97/97', false, 'width 2.46 rounds to 2.5'] };
T.C54 = () => { const c = cr.filter(r => /colon/i.test(r.arm)).map(r => 100 * r.recon_AJ_CIF_max_abs_err_vs_true); const rc = crR ? crR.filter(r => /colon/i.test(r.arm)).map(r => 100 * r.recon_AJ_CIF_max_abs_err_vs_true) : [];
  return [`committed ${c.map(x => fx(x, 1)).join('/')} pp; re-run ${rc.map(x => fx(x, 1)).join('/')} pp`, rc.length ? rc.every(x => rnd(x, 0) <= 1) : c.every(x => rnd(x, 0) <= 1), rc.length > 0, 'max abs CIF error per colon arm; committed file not reproduced by the pinned script'] };
T.C55 = T.C19;
const hh = J('realipd/headtohead_results.json');
const hhCb = hh.per_dataset.some(r => r.ds.startsWith('cbio'));
const hs = (h) => h.summary;
T.C56 = () => { const e = hs(hh).equal_density, r = hhR && hs(hhR).equal_density;
  const okf = (x) => fx(x.registry_exact_median_logHR_err, 3) === '0.148' && fx(x.digitized_noisy_median_logHR_err, 3) === '0.139' && x.registry_le_digitized === '17/25';
  return [`committed ${e.registry_exact_median_logHR_err} vs ${e.digitized_noisy_median_logHR_err}, ${e.registry_le_digitized}; re-run ${r ? r.registry_exact_median_logHR_err + ' vs ' + r.digitized_noisy_median_logHR_err + ', ' + r.registry_le_digitized : '-'}`,
    r ? okf(r) : okf(e), !!r, 'committed file (25 datasets) is not reproduced by the pinned engine (31 non-cBioPortal datasets; the default reconstruction is now the QP)'] };
T.C57 = () => { const e = hs(hh).realistic, r = hhR && hs(hhR).realistic;
  const okf = (x) => fx(x.digitized_K25_noisy_median_logHR_err, 3) === '0.041' && fx(x.registry_K8_exact_median_logHR_err, 3) === '0.148';
  return [`committed ${e.digitized_K25_noisy_median_logHR_err} vs ${e.registry_K8_exact_median_logHR_err}; re-run ${r ? r.digitized_K25_noisy_median_logHR_err + ' vs ' + r.registry_K8_exact_median_logHR_err + ', registry <= digitised ' + r.registry_le_digitized : '-'}`,
    r ? okf(r) : okf(e), !!r, ''] };
const rp = J('validate/real_pipeline_headtohead_results.json').summary;
T.C58 = () => [`with NAR ${rp.censoring_informed.median} (${rp.censoring_informed.within_20pct}/${rp.censoring_informed.n}); without ${rp.curve_only.median} (p90 ${rp.curve_only.p90})`,
  fx(rp.censoring_informed.median, 2) === '1.09' && rp.censoring_informed.within_20pct === 9 && fx(rp.curve_only.median, 2) === '1.30', false, 'committed result has n=42 scored, not 10; 1.30 / 18.7x / 9/10 appear only in HEADTOHEAD.md prose'];
T.C59 = () => { const co = med(big.map(foldCO)), qp = tq.big.qp.median_fold; return [`pipeline ${fx(100 * (rp.censoring_informed.median - 1), 0)}%; curve-only ${fx(100 * (co - 1), 0)}%; QP ${fx(100 * (qp - 1), 0)}%`,
  fx(100 * (rp.censoring_informed.median - 1), 0) === '9' && fx(100 * (co - 1), 0) === '12' && fx(100 * (qp - 1), 0) === '5', false, 'curve-only >=100/arm is 15% (12% only excluding TCGA)'] };
const ae = J('realipd/advanced_estimators_results.json').summary.tcga_heavily_censored;
T.C60 = () => { const v = ['censor_to_tail', 'maxent_ensemble', 'wasserstein_barycenter'].map(k => ae[k].median_fold); return [v.join(' / ') + ` (n=${ae.n})`, v.every(x => fx(x, 1) === '1.5'), false, '1.558 and 1.551 round to 1.6'] };
T.C61 = () => { const b = med(tcga.map(foldCI)); return [`TCGA censoring-informed ${fx(b, 2)}; titman_qp tcga ${tq.tcga.qp.median_fold}`, fx(b, 2) === '1.05', false, ''] };
const nf = J('realipd/nar_fusion_results.json').summary;
T.C62 = () => [`fusion ${nf.all.fusion_nar_qp.median_fold} vs QP ${nf.all.qp_curve_plus_events.median_fold}; TCGA ${nf.heavily_censored_tcga.fusion_nar_qp.within20}`, fx(nf.all.fusion_nar_qp.median_fold, 2) === '1.05' && fx(nf.all.qp_curve_plus_events.median_fold, 2) === '1.05' && nf.heavily_censored_tcga.fusion_nar_qp.within20 === '20/20', false, '"heavily-censored TCGA" here has 20 cohorts (all cBioPortal), elsewhere 14'];
const aec = J('realipd/abstract_events_coverage.json').summary, enr = J('realipd/cohort_enrichment_manifest.json');
T.C63 = () => [`${aec.hr_marginal_gain}/${aec.rows} = ${fx(100 * aec.hr_marginal_gain / aec.rows, 1)}%; promoted ${enr.hr_promoted}/${enr.considered}; cross-check ${enr.hr_crosscheck}`,
  fx(100 * aec.hr_marginal_gain / aec.rows, 0) === '15' && enr.hr_promoted === 8 && enr.considered === 155 && enr.hr_crosscheck === 26, false, ''];
T.C64 = () => [`${ma.reconstructed_QP.pooled_HR} vs ${ma.true_IPD.pooled_HR}; k=${ma.k}; tau2 ${ma.reconstructed_QP.tau2} vs ${ma.true_IPD.tau2}`,
  fx(ma.reconstructed_QP.pooled_HR, 2) === '2.64' && fx(ma.true_IPD.pooled_HR, 2) === '2.50' && ma.k === 14 && fx(ma.reconstructed_QP.tau2, 2) === '0.20' && fx(ma.true_IPD.tau2, 2) === '0.15', false, ''];
T.C65 = () => { const b = census.reliability_bands_broad; const n = b.reliable_K_ge_6 + b.borderline_K_eq_5 + b.weak_K_3_to_4; return [`${census.pct_of_universe.tierA_strict}-${fx(100 * 605 / census.universe_trials_with_results, 2)}%; ${fx(100 * b.reliable_K_ge_6 / n, 0)}%`, fx(census.pct_of_universe.tierA_strict, 1) === '0.4' && fx(100 * 605 / census.universe_trials_with_results, 1) === '0.8' && fx(100 * b.reliable_K_ge_6 / n, 0) === '34', false, ''] };
T.C66 = () => [null, null, false, 'no committed result or cited source'];
T.C67 = T.C20;
T.C68 = T.C05;
const tb = J('realipd/tierb_validation_results.json').summary;
T.C69 = () => { const ex = tb.non_exponential_examples.filter(r => !r.ds.startsWith('cbio') && r.exp_RMST_err >= 30).map(r => r.exp_RMST_err); const b = tb.non_exponential_examples.find(r => r.ds === 'bmt');
  return [`${tb.shape_model_arm_RMST_pcterr.exponential}%; strongly non-exponential ${ex.join('/')}; bmt ${b.exp_RMST_err}->${b.weibull_RMST_err}`,
    fx(tb.shape_model_arm_RMST_pcterr.exponential, 0) === '7' && fx(Math.min(...ex), 0) === '40' && fx(Math.max(...ex), 0) === '58' && fx(b.exp_RMST_err, 0) === '58' && fx(b.weibull_RMST_err, 0) === '14', false, 'smallest strongly non-exponential error is 37.9% (pharmacoSmoking), 38.7% (veteran)'] };

// worked example result feeds C41 when present
const we = path.join(ROOT, 'results/worked_example.json');
if (fs.existsSync(we)) { const w = JSON.parse(fs.readFileSync(we, 'utf8')); T.C41 = () => [w.summary, w.paper_claim_ok, true, w.note]; }

const claims = fs.readFileSync(path.join(ROOT, 'trace/claims.csv'), 'utf8').trim().split(/\r?\n/).slice(1)
  .map(l => l.match(/("([^"]*)"|[^,]*)(,|$)/g).map(x => x.replace(/,$/, '').replace(/^"|"$/g, '')));
const q = (s) => '"' + String(s == null ? '' : s).replace(/"/g, "'") + '"';
const out = ['id,line,displayed,derived,class,note'];
for (const c of claims) {
  const [id, line, disp] = c;
  let d = null, ok = null, rec = false, note = '';
  try { [d, ok, rec, note] = T[id](); } catch (e) { note = 'trace error: ' + e.message; }
  const k = ok == null ? 'U' : cls(ok, rec);
  out.push([id, line, q(disp), q(d), k, q(note)].join(','));
}
fs.mkdirSync(path.dirname(OUT), { recursive: true });
fs.writeFileSync(OUT, out.join('\n') + '\n');
const n = { R: 0, C: 0, W: 0, U: 0 }; out.slice(1).forEach(l => n[l.split(',').slice(-2)[0]] !== undefined && 0);
for (const l of out.slice(1)) { const m = l.match(/,(R|C|W|U),"[^"]*"$/); if (m) n[m[1]]++; }
console.log(`trace: ${claims.length} claims; R ${n.R}, C ${n.C}, W ${n.W}, U ${n.U}`);
