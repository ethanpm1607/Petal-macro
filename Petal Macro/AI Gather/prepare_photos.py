# AI Gather - gets new photos ready to train. License GPL-3.0.
#   python prepare_photos.py mark     the AI marks the new photos by itself, in the "to_check" folder. A person has to correct them
#   python prepare_photos.py pack     joins the corrected photos with the old ones and makes new_dataset.zip for "4 TRAIN TONIGHT.bat"
# It never changes the "photos" folder or the "dataset" folder.
import collections, glob, os, random, sys, zipfile
import cv2, numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); os.chdir(HERE)
W, H = 1536, 807                                                  # size of the photos in the dataset
NOT_SURE = 'NOT SURE'                                             # extra class, only for correcting: these boxes are blurred, so they teach nothing wrong


def names():
    t = open('dataset/data.yaml', encoding='utf-8').read().splitlines()
    return [l.split(':', 1)[1].strip() for l in t if l.startswith('  ') and l.strip()[0].isdigit()]


def iou(a, b):
    x = max(0, min(a[2], b[2]) - max(a[0], b[0])) * max(0, min(a[3], b[3]) - max(a[1], b[1]))
    return x / ((a[2] - a[0]) * (a[3] - a[1]) + (b[2] - b[0]) * (b[3] - b[1]) - x + 1e-9)


def pictures(folder): return sorted(f for f in glob.glob(folder + '/*') if f.lower().endswith(('.jpg', '.png')))


def base(f): return os.path.splitext(os.path.basename(f))[0]


def mark():
    from ultralytics import YOLO
    N = names(); ring = N.index('Duplicate'); known = [base(f) for s in ('train', 'val') for f in pictures('dataset/images/' + s)]
    todo = [f for f in pictures('photos') if not any(k.endswith(base(f)) for k in known) and not os.path.exists(f'to_check/labels/{base(f)}.txt')]
    models = [YOLO(f'models/modes/{m}.pt') for m in ('Max', 'Precise') if os.path.exists(f'models/modes/{m}.pt')]
    if not models: sys.exit('models/modes/Max.pt or Precise.pt is missing. They are on the PC where you trained.')
    for m in models:
        if [m.names[i] for i in range(len(m.names))] != N: sys.exit('The model and dataset/data.yaml do not have the same tokens in the same order.')
    if not todo: sys.exit('There are no new photos in the "photos" folder.')
    os.makedirs('to_check/images', exist_ok=True); os.makedirs('to_check/labels', exist_ok=True)
    for c in ('classes.txt', 'labels.txt'): open('to_check/labels/' + c, 'w').write('\n'.join(N + [NOT_SURE]) + '\n')      # some programs ask for one name and some for the other
    count = collections.Counter()
    for n, f in enumerate(todo, 1):
        im = cv2.imread(f)
        if im is None: print('Cannot read', f); continue
        h, w = im.shape[:2]; found = []
        for m in models:
            q = m.predict(im, imgsz=960, conf=.12, iou=.6, verbose=False)[0].boxes
            found += [(float(s), int(c), [float(v) for v in b]) for c, s, b in zip(q.cls, q.conf, q.xyxy)]
        groups = []                                               # the same token seen by both models is one box. A ring and the token inside are two
        for d in sorted(found, reverse=True):
            g = next((g for g in groups if (g[0][1] == ring) == (d[1] == ring) and iou(g[0][2], d[2]) > .45), None)
            g.append(d) if g else groups.append([d])
        out = []
        for g in groups:
            if len(g) < 2 and g[0][0] < .25: continue
            c = g[0][1]
            if g[0][0] < .45 or len({d[1] for d in g}) > 1: c = len(N) # little or no agreement: the person decides
            x0, y0, x1, y1 = g[0][2]; out.append(f'{c} {(x0 + x1) / 2 / w:.6f} {(y0 + y1) / 2 / h:.6f} {(x1 - x0) / w:.6f} {(y1 - y0) / h:.6f}'); count[(N + [NOT_SURE])[c]] += 1
        cv2.imwrite(f'to_check/images/{base(f)}.jpg', im, [1, 95]); open(f'to_check/labels/{base(f)}.txt', 'w').write('\n'.join(out) + ('\n' if out else ''))
        if n % 20 == 0: print(n, 'of', len(todo), flush=True)
    print(f'\nDONE: {len(todo)} photos in "to_check".'); [print(f'  {k:18}{v}') for k, v in count.most_common()]


def pack():
    N = names(); photos = [f for f in pictures('to_check/images') if os.path.exists(f'to_check/labels/{base(f)}.txt')]
    if not photos: sys.exit('Nothing in "to_check". Run "mark" first.')
    L = {}
    for f in photos:
        L[f] = [(int(l.split()[0]), *map(float, l.split()[1:5])) for l in open(f'to_check/labels/{base(f)}.txt') if l.strip()]
        if any(not 0 <= b[0] <= len(N) for b in L[f]): sys.exit(f'{base(f)}: a token that does not exist in the list. Use classes.txt from to_check/labels.')
    # exam: whole minutes, so two photos taken together never end one on each side. About 1 of every 5, with the same mix of tokens
    minute = collections.defaultdict(list); [minute[base(f)[:13]].append(f) for f in photos]
    if len(minute) < 5: sys.exit('Take photos in at least 5 different minutes, so the exam is fair.')
    total = collections.Counter(b[0] for f in photos for b in L[f] if b[0] < len(N)); random.seed(1); best = None
    # a minute that is already in the old exam goes to the exam too: if the AI learned from it, the new model would have an unfair advantage
    seen = {'_'.join(base(f).split('_')[-3:])[:13] for f in pictures('dataset/images/val')}; must = sorted(m for m in minute if m in seen); keys = sorted(m for m in minute if m not in seen); fixed = sum(len(minute[m]) for m in must)
    for _ in range(20000):
        v = must + random.sample(keys, random.randint(0 if must else 1, max(1, len(keys) // 3)) if keys else 0); fs = [f for m in v for f in minute[m]]
        if not .12 * len(photos) <= len(fs) <= max(.30 * len(photos), fixed): continue
        k = collections.Counter(b[0] for f in fs for b in L[f]); s = sum(abs(k[c] / total[c] - .2) for c in total)
        if best is None or s < best[0]: best = (s, set(fs))
    if best is None: sys.exit('The photos are too close together to make an exam. Take some in other minutes.')
    exam = best[1]; done = collections.Counter()
    with zipfile.ZipFile('new_dataset.tmp', 'w', zipfile.ZIP_STORED) as z:
        for s in ('train', 'val'):                                # the old ones, as they are: new_dataset.zip takes the place of the whole dataset
            for f in pictures('dataset/images/' + s):
                t = f'dataset/labels/{s}/{base(f)}.txt'; z.write(f, f'images/{s}/{os.path.basename(f)}'); z.writestr(f'labels/{s}/{base(f)}.txt', open(t).read() if os.path.exists(t) else ''); done[s] += 1
        old = dict(done); have = set(z.namelist())
        for f in photos:
            im = cv2.imread(f); h, w = im.shape[:2]; soft = cv2.GaussianBlur(im, (0, 0), 22); m = np.zeros((h, w), bool); s = 'val' if f in exam else 'train'; name = 'new_' + base(f)
            if f'images/{s}/{name}.jpg' in have or f"images/{'train' if s == 'val' else 'val'}/{name}.jpg" in have: continue
            box = lambda b, p=0: (slice(max(0, int((b[2] - b[4] / 2) * h) - p), int((b[2] + b[4] / 2) * h) + p), slice(max(0, int((b[1] - b[3] / 2) * w) - p), int((b[1] + b[3] / 2) * w) + p))
            for b in L[f]:
                if b[0] == len(N): m[box(b)] = True
            for b in L[f]:
                if b[0] < len(N): m[box(b, 2)] = False            # never blurs a token that is marked
            im[m] = soft[m]; ok, j = cv2.imencode('.jpg', cv2.resize(im, (W, H), interpolation=cv2.INTER_AREA), [1, 90])
            z.writestr(f'images/{s}/{name}.jpg', j.tobytes()); z.writestr(f'labels/{s}/{name}.txt', ''.join(f'{b[0]} {b[1]:.6f} {b[2]:.6f} {b[3]:.6f} {b[4]:.6f}\n' for b in L[f] if b[0] < len(N))); done[s] += 1
        z.writestr('data.yaml', 'names:\n' + ''.join(f'  {i}: {n}\n' for i, n in enumerate(N)) + 'path: .\ntrain: images/train\nval: images/val\n')
    os.replace('new_dataset.tmp', 'new_dataset.zip')
    print(f"DONE: new_dataset.zip. To learn: {old.get('train', 0)} -> {done['train']}. For the exam: {old.get('val', 0)} -> {done['val']}.\nNow close the game and open \"4 TRAIN TONIGHT.bat\".")


if __name__ == '__main__':
    if sys.argv[1:] == ['mark']: mark()
    elif sys.argv[1:] == ['pack']: pack()
    else: print(__doc__ or open(__file__, encoding='utf-8').read().split('import')[0])
