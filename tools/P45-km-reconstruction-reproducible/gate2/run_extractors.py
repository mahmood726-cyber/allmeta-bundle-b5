"""Gate 2 capture: run each repository's own curve extractor on the synthetic figures.

python -I gate2/run_extractors.py <archive-root> [variant]     (variant "close" = PREREG amendment A2)
Extractor code is vendored unchanged in gate2/vendor/ (hashes in app/SOURCE_SHA256). No scoring here: outputs are
written to gate2/captured/extractions.json and scored in R (R/gate2_score.R).
X1 wasserstein vector_km_extractor.extract_vector_km(pdf)
X2 kmcurve vector_km.extract_km_from_pdf(pdf, 0, n_arms=2, monotone="decreasing")
X3 kmcurve raster path on the PNG: detect_plot_box (automatic) + 2-click calibration from the recorded tick pixels,
   then the curve steps of raster_km.raster_to_ipd (dark_curve_cloud -> column_curve_points -> calibrate_points ->
   separate_arms -> sort, clip(value / scale), cumulative minimum), stopping before its IPD call.
"""
import json, os, sys, time, traceback

ROOT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else '.')
V = os.path.join(ROOT, 'gate2', 'vendor')
sys.path[:0] = [os.path.join(V, 'wasserstein'), os.path.join(V, 'kmcurve')]

import numpy as np
from PIL import Image
from vector_km_extractor import extract_vector_km                       # wasserstein
import vector_km as KV                                                  # kmcurve
import raster_km as KR                                                  # kmcurve
from manual_calibration import axis_from_clicks, calibrate_points       # kmcurve

VAR = sys.argv[2] if len(sys.argv) > 2 else ''
SFX = '_' + VAR if VAR else ''
truth = json.load(open(os.path.join(ROOT, 'gate2', 'truth%s.json' % SFX), encoding='utf-8'))
FIG = os.path.join(ROOT, 'gate2', 'figures' + SFX)


def lst(a):
    return [float(x) for x in np.asarray(a, dtype=float).ravel()]


def x1(fig):
    ex = extract_vector_km(os.path.join(FIG, fig['id'] + '.pdf'))
    if ex is None:
        return {'returned': False}
    return {'returned': True, 'y_is_percent': ex.get('y_is_percent'),
            'arms': [{'label': a.get('label'), 'role': a.get('role'), 'time': lst(a['times']), 'surv': lst(a['survivals'])}
                     for a in ex['arms']]}


def x2(fig):
    res = KV.extract_km_from_pdf(os.path.join(FIG, fig['id'] + '.pdf'), 0, n_arms=2, monotone='decreasing')
    if not res:
        return {'returned': False}
    scale = 100.0 if fig['yaxis'] == 'percent' else 1.0
    pr = res[0]
    return {'returned': True, 'n_panels': len(res),
            'arms': [{'label': a.label, 'identity': getattr(a, 'identity', '') or '', 'time': lst(a.time),
                      'surv': lst(np.asarray(a.value, dtype=float) / scale)} for a in pr.arms]}


def x3(fig):
    g = np.asarray(Image.open(os.path.join(FIG, fig['id'] + '.png')).convert('L'), dtype=np.uint8)
    plot = KR.detect_plot_box(g)
    if plot is None:
        return {'returned': False, 'reason': 'detect_plot_box returned None'}
    xfit = axis_from_clicks([tuple(r) for r in fig['x_refs']])
    yfit = axis_from_clicks([tuple(r) for r in fig['y_refs']])
    cloud = KR.column_curve_points(KR.dark_curve_cloud(g, plot), n_curves=2)
    if cloud.size == 0:
        return {'returned': False, 'reason': 'empty cloud'}
    t, v = calibrate_points(cloud, xfit, yfit, monotone='none')
    gap = max(0.02 * (float(np.ptp(v)) or 1.0), 1e-6)
    arms = KV.separate_arms(np.column_stack([t, v]), n_arms=2, gap=gap)
    scale = 100.0 if fig['yaxis'] == 'percent' else 1.0
    out = []
    for i, ac in enumerate(arms):
        if ac.size == 0:
            continue
        o = np.argsort(ac[:, 0]); tt, vv = ac[o, 0], ac[o, 1]
        s = np.minimum.accumulate(np.clip(vv / scale, 0.0, 1.0))
        out.append({'label': 'arm%d' % i, 'time': lst(tt), 'surv': lst(s)})
    return {'returned': True, 'plot_box': [int(plot.x0), int(plot.y0), int(plot.x1), int(plot.y1)], 'arms': out}


out = {'figures': {}}
t0 = time.time()
for fig in truth['figures']:
    rec = {}
    for name, fn in (('X1', x1), ('X2', x2), ('X3', x3)):
        try:
            rec[name] = fn(fig)
        except Exception as e:                       # an extractor failure is a result, recorded with its message
            rec[name] = {'returned': False, 'reason': 'exception: %s: %s' % (type(e).__name__, str(e)[:200])}
    out['figures'][fig['id']] = rec
os.makedirs(os.path.join(ROOT, 'gate2', 'captured'), exist_ok=True)
with open(os.path.join(ROOT, 'gate2', 'captured', 'extractions%s.json' % SFX), 'w', encoding='utf-8', newline='\n') as fh:
    json.dump(out, fh, indent=0, sort_keys=True)
    fh.write('\n')
n = len(out['figures'])
print('gate2 capture%s: %d figures; returned X1 %d, X2 %d, X3 %d (%.0f s)' % (SFX, n,
      sum(r['X1']['returned'] for r in out['figures'].values()), sum(r['X2']['returned'] for r in out['figures'].values()),
      sum(r['X3']['returned'] for r in out['figures'].values()), time.time() - t0))
