# AI Gather - looks through all your photos for the tokens the AI knows the least.
# It only reads the photos and makes small pictures of what it found, in the "rare" folder. It changes and deletes nothing.
import glob, json, os, sys, time
import cv2, numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); os.chdir(HERE)
RARE = ['Bear Morph', 'Inspire', 'Melody', 'Haste', 'Surprise Party', 'bloom', 'Pollen Mark', 'Baby Love', 'Festive Mark', 'puppy ball', 'Bomb red', 'Bomb', 'Summon Frog', 'Other']
KEEP, GAP, SIDE, COLS = 72, 9, 150, 9                              # per token: how many, seconds between two photos, size of each picture, columns
SKIP = ('20261223_0758', '20261223_0759', '20261223_0800', '20261223_0801', '20261223_0802', '20261223_0803', '20261223_0804', '20261223_0805')   # these may show other windows


def iou(a, b):
    w = min(a[2], b[2]) - max(a[0], b[0]); h = min(a[3], b[3]) - max(a[1], b[1])
    if w <= 0 or h <= 0: return 0
    return w * h / ((a[2] - a[0]) * (a[3] - a[1]) + (b[2] - b[0]) * (b[3] - b[1]) - w * h)


def brown(im, b):
    """Bear Morph is almost never seen, so the AI does not know it. It is found by its color: how much of the middle of the ring is bear brown"""
    x0, y0, x1, y1 = [max(0, int(a)) for a in b]; q = im[y0:y1, x0:x1]
    if min(q.shape[:2]) < 16: return 0
    h, s, v = cv2.split(cv2.cvtColor(cv2.resize(q, (48, 48), interpolation=cv2.INTER_AREA), cv2.COLOR_BGR2HSV)); yy, xx = np.mgrid[:48, :48]; m = (abs(xx - 23.5) < 9) & (abs(yy - 23.5) < 16)
    return float(((h >= 7) & (h <= 19) & (s > 70) & (s < 205) & (v > 45) & (v < 190))[m].mean())


def seconds(f):
    try: return time.mktime(time.strptime(os.path.basename(f)[:15], '%Y%m%d_%H%M%S'))
    except ValueError: return 0


def models():
    """The best ones of the last training"""
    out = []
    for name, mode in (('yolo11m', 'Precise'), ('yolo26s', 'Balanced')):
        f = [f'models/modes/{mode}.pt', *sorted(glob.glob(f'results/night*/{name}/weights/best.pt'), key=os.path.getmtime, reverse=True)]
        f = [x for x in f if os.path.exists(x)]
        if f: out.append(f[0])
    return out or ['models/current.pt']


def main(folder='photos', out='rare'):
    import torch
    from ultralytics import YOLO
    dev = 0 if torch.cuda.is_available() else 'cpu'
    known = {os.path.basename(f).split('_', 1)[1][:19] for f in glob.glob('dataset*/images/*/*') if '_' in os.path.basename(f)}
    P = [f for f in sorted(glob.glob(os.path.join(folder, '*.jpg'))) if os.path.basename(f)[:19] not in known and not os.path.basename(f).startswith(SKIP)]
    use = models(); M = [YOLO(f) for f in use]; names = M[0].names
    print(f'{len(P)} photos to look at (without the ones already used).\nModels: {", ".join(use)}\n'); found = {n: [] for n in [*RARE, 'Unsure']}; t0 = time.time(); step = 16 if dev == 0 else 4
    for i in range(0, len(P), step):
        part = [(f, im) for f in P[i:i + step] if (im := cv2.imread(f)) is not None]
        if not part: continue
        every = [m.predict([im for _, im in part], imgsz=960, conf=.05, iou=.6, device=dev, verbose=False) for m in M]
        for k, (f, im) in enumerate(part):
            groups = []; H = im.shape[0]
            for j, r in enumerate(every):
                b = r[k].boxes
                for c, s, x in zip(b.cls.tolist(), b.conf.tolist(), b.xyxy.tolist()):
                    n = names[int(c)]
                    if n == 'Duplicate' and s > .3 and (w := brown(im, x)) > .4: found['Bear Morph'].append((round(w, 3), f, x, 'Bear Morph'))
                    if n == 'Duplicate' or (x[1] + x[3]) / 2 < H * .105: continue                      # above that line there are only buffs and menus
                    g = next((g for g in groups if iou(g['b'], x) > .45), None)
                    if g is None: groups.append(g := {'b': x, 'v': {}})
                    q = g['v'].setdefault(n, [0] * len(M)); q[j] = max(q[j], s)
            for g in groups:
                v = {n: sum(q) / len(M) for n, q in g['v'].items()}; top = max(v, key=v.get)
                for n, s in v.items():
                    if n in RARE and (n == top or s > .15): found[n].append((round(s, 3), f, g['b'], top))
                if .12 < v[top] < .45 and len(v) > 1: found['Unsure'].append((round(v[top], 3), f, g['b'], top))
        n = i + len(part)
        if i // step % 10 == 0: print(f'\r{n} of {len(P)}   {n / max(time.time() - t0, .1):.0f} photos per second   ', end='', flush=True)
    os.makedirs(out, exist_ok=True); info = {}; print('\n\nFound:')
    for n, L in found.items():
        L.sort(key=lambda q: -q[0]); pick = []
        for q in L:
            if len(pick) >= KEEP: break
            t = seconds(q[1])
            if any(q[1] == p[1] or (t and abs(t - seconds(p[1])) < GAP) for p in pick): continue
            pick.append(q)
        old = os.path.join(out, n + '.jpg')
        if os.path.exists(old): os.remove(old)
        info[n] = [{'photo': os.path.basename(f), 'sure': s, 'box': [round(a) for a in b], 'looks': top} for s, f, b, top in pick]; print(f'  {n:18}{len(pick)}')
        if not pick: continue
        sheet = np.full(((len(pick) + COLS - 1) // COLS * (SIDE + 18), COLS * SIDE, 3), 30, np.uint8)
        for k, (s, f, b, top) in enumerate(pick):
            im = cv2.imread(f); r = max(b[2] - b[0], b[3] - b[1]) * .8 + 8; cx, cy = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2; y, x = k // COLS * (SIDE + 18), k % COLS * SIDE
            M2 = np.float32([[SIDE / (2 * r), 0, SIDE / 2 - cx * SIDE / (2 * r)], [0, SIDE / (2 * r), SIDE / 2 - cy * SIDE / (2 * r)]])
            sheet[y + 18:y + 18 + SIDE, x:x + SIDE] = cv2.warpAffine(im, M2, (SIDE, SIDE), flags=cv2.INTER_AREA)
            cv2.putText(sheet, f'{k} {s:.2f}' + ('' if top == n else ' ' + top[:9]), (x + 3, y + 13), cv2.FONT_HERSHEY_SIMPLEX, .42, (255, 255, 255), 1, cv2.LINE_AA)
        cv2.imwrite(old, sheet, [cv2.IMWRITE_JPEG_QUALITY, 88])
    json.dump(info, open(os.path.join(out, 'list.json'), 'w'), indent=0); print(f'\nDONE in {(time.time() - t0) / 60:.0f} min. Everything is in the "{out}" folder.')


if __name__ == '__main__': main(*sys.argv[1:])
