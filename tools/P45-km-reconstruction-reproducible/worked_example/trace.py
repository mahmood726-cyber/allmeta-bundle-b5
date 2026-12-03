"""Worked example digitisation (QUEST trial, Nat Med 2024; Fig. 2a inset, CC BY 4.0).
python -I worked_example/trace.py <archive-root>
Input: worked_example/source/fig2_full.png (the publisher's full-size Fig. 2). Calibration: tick-mark pixel centres
of the inset axes, located by scanning the image (printed below) and paired with the printed tick labels:
x 0,5,...,35 months; y 0, 0.1, ..., 0.4 cumulative incidence.
A) colour tracer (amendment A3): per pixel column, median row of red (placebo) / blue (QLQX) pixels inside the inset.
B) kmcurve raster path X3 as pre-registered (dark-pixel cloud, column points, separate_arms) on the inset, same clicks.
Writes worked_example/digitised_colour.csv and digitised_x3.csv (arm, time, cuminc, surv)."""
import csv, os, sys
import numpy as np
from PIL import Image

ROOT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else '.')
W = os.path.join(ROOT, 'worked_example')
im = np.asarray(Image.open(os.path.join(W, 'source', 'fig2_full.png')).convert('RGB')).astype(int)
g = im.mean(axis=2)


def runs(mask):
    idx = np.where(mask)[0]
    out, s, p = [], idx[0], idx[0]
    for i in idx[1:]:
        if i != p + 1:
            out.append((s + p) / 2); s = i
        p = i
    out.append((s + p) / 2)
    return out


# inset axes: x-axis line is the long dark row near y=321, y-axis the dark column near x=193 (panel a only, x < 740)
xt = [190 + v for v in runs(g[325, 190:600] < 120)]
yt = [50 + v for v in runs(g[50:330, 189] < 120)]
assert len(xt) == 8 and len(yt) == 5, (xt, yt)
x_refs = list(zip(xt, [0, 5, 10, 15, 20, 25, 30, 35]))
y_refs = list(zip(yt, [0.4, 0.3, 0.2, 0.1, 0.0]))
print('x clicks (px, months):', x_refs)
print('y clicks (px, cumulative incidence):', y_refs)
mx, bx = np.polyfit([p for p, v in x_refs], [v for p, v in x_refs], 1)
my, by = np.polyfit([p for p, v in y_refs], [v for p, v in y_refs], 1)
X0, X1 = int(round(xt[0])) + 1, int(round((37.0 - bx) / mx))    # columns from t=0 to 37 months (last curve end)
Y0, Y1 = 55, int(round(yt[-1])) - 1                                       # above the inset x-axis line

R, G_, B = im[..., 0], im[..., 1], im[..., 2]
masks = {'Placebo': (R > 170) & (G_ < 110) & (B < 110), 'QLQX': (B > 140) & (R < 140) & (B - R > 50)}
rows = []
for arm, m in masks.items():
    for c in range(X0, X1 + 1):
        r = np.where(m[Y0:Y1, c])[0]
        if r.size == 0:
            continue
        ci = my * (Y0 + float(np.median(r))) + by
        rows.append((arm, round(mx * c + bx, 4), round(ci, 5)))
with open(os.path.join(W, 'digitised_colour.csv'), 'w', newline='\n') as fh:
    w = csv.writer(fh, lineterminator='\n'); w.writerow(['arm', 'time', 'cuminc'])
    w.writerows(rows)
print('colour tracer: %s points' % {a: sum(1 for r in rows if r[0] == a) for a in masks})

# B) pre-registered X3 path (kmcurve raster) on the inset
sys.path.insert(0, os.path.join(ROOT, 'gate2', 'vendor', 'kmcurve'))
import raster_km as KR, vector_km as KV
from manual_calibration import axis_from_clicks, calibrate_points
gray = np.asarray(Image.open(os.path.join(W, 'source', 'fig2_full.png')).convert('L'), dtype=np.uint8)
plot = KR.PlotBox(x0=int(round(xt[0])), y0=Y0, x1=X1, y1=int(round(yt[-1])))
cloud = KR.column_curve_points(KR.dark_curve_cloud(gray, plot), n_curves=2)
t, v = calibrate_points(cloud, axis_from_clicks(x_refs), axis_from_clicks(y_refs), monotone='none')
gap = max(0.02 * (float(np.ptp(v)) or 1.0), 1e-6)
arms = KV.separate_arms(np.column_stack([t, v]), n_arms=2, gap=gap)
rows = []
for i, ac in enumerate(arms):                       # cumulative incidence rises: track 0 (higher) = placebo by position
    o = np.argsort(ac[:, 0]); tt, vv = ac[o, 0], np.maximum.accumulate(np.clip(ac[o, 1], 0, 1))
    rows += [(['Placebo', 'QLQX'][i], round(float(a), 4), round(float(b), 5)) for a, b in zip(tt, vv)]
with open(os.path.join(W, 'digitised_x3.csv'), 'w', newline='\n') as fh:
    w = csv.writer(fh, lineterminator='\n'); w.writerow(['arm', 'time', 'cuminc'])
    w.writerows(rows)
print('X3 path: %d points' % len(rows))
