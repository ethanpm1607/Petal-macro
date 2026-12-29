# Trains the token model on your graphics card and puts it in place only if it is better. Uses Ultralytics YOLO (AGPL-3.0).
import ctypes, glob, json, os, shutil, sys, time, zipfile
os.environ['YOLO_AUTOINSTALL'] = 'False'
HERE = os.path.dirname(os.path.abspath(__file__)); os.chdir(HERE)
TEST = '--test' in sys.argv; NIGHT = '--night' in sys.argv
# the modes you can choose in the macro: one model for each
MODES = {'yolo11s': 'Fast', 'yolo26s': 'Balanced', 'yolo11m': 'Precise', 'yolo26m': 'Max', 'yolo11n': 'Test', 'yolo26n': 'Test 2'}
OUT = os.path.join(HERE, 'results', 'test' if TEST else 'night' if NIGHT else 'new')


def data_file():
    from ultralytics.utils import YAML                                                        # its own reader: no extra package needed
    d = YAML.load('dataset/data.yaml'); d['path'] = os.path.join(HERE, 'dataset')
    os.makedirs('results', exist_ok=True); f = os.path.join(HERE, 'results', 'data.yaml')
    YAML.save(f, d)
    return f


def new_photos(wait=False):
    """Puts new_dataset.zip in place of the dataset. The old one is kept."""
    z = 'new_dataset.zip'; told = 0
    while wait and not os.path.exists(z):
        if not told: print('\nWaiting for the new photos. They arrive by themselves. You can leave this window open and go to sleep.')
        told = 1; time.sleep(5)
    if not os.path.exists(z): return
    while True:                                                                               # it may still be copying
        try:
            with zipfile.ZipFile(z) as f:
                if f.testzip() is None: break
        except (OSError, zipfile.BadZipFile): pass
        time.sleep(3)
    shutil.rmtree('dataset_tmp', ignore_errors=True)
    with zipfile.ZipFile(z) as f: f.extractall('dataset_tmp')
    i = 1
    while os.path.exists(f'dataset_old{i}'): i += 1
    if os.path.isdir('dataset'): os.rename('dataset', f'dataset_old{i}')
    os.rename('dataset_tmp', 'dataset'); os.replace(z, 'dataset.zip')
    print(f"\nNew photos ready: {len(glob.glob('dataset/images/train/*'))} to learn, {len(glob.glob('dataset/images/val/*'))} for the exam")


def save_modes(trained, score, test):
    """Keeps each model as a mode: models/modes/<name>.onnx. A mode only changes if the new one is better."""
    from ultralytics import YOLO
    from vision import Vision
    import cv2
    d = os.path.join('results', 'test modes') if test else os.path.join('models', 'modes'); os.makedirs(d, exist_ok=True)
    f = os.path.join(d, 'modes.json'); info = json.load(open(f)) if os.path.exists(f) else {}
    im = cv2.imread(sorted(glob.glob('dataset/images/val/*'))[0]); print('\nSaving the modes...')
    for name, w, s, r in trained:
        mode = MODES.get(name, name); pt = os.path.join(d, mode + '.pt'); before = 0
        try:
            if os.path.exists(pt): before = score(pt)[0]
            if s < before: print(f'  {mode} ({name}): stays as it was ({before:.1%}, the new one {s:.1%})'); continue
            onnx = YOLO(w).export(format='onnx', imgsz=(192, 320) if test else (544, 960), opset=17, simplify=False, device='cpu', end2end=False)
            Vision(onnx).see(im)                                                              # it must open
            shutil.copy(onnx, os.path.join(d, mode + '.onnx')); shutil.copy(w, pt)
            info[mode] = {'model': name, 'score': round(s, 4), 'finds': round(r, 4)}; print(f'  {mode} ({name}): {s:.1%}')
        except Exception as e: print(f'  {mode} ({name}) was not saved: {type(e).__name__}: {str(e)[:200]}')
    json.dump(info, open(f, 'w'), indent=1)


def main():
    import torch
    from ultralytics import YOLO
    if not TEST and not torch.cuda.is_available(): sys.exit('The NVIDIA card was not found. Run "1 SETUP.bat" and send me a screenshot.')
    if os.name == 'nt': ctypes.windll.kernel32.SetThreadExecutionState(0x80000001)      # the PC does not go to sleep while it trains
    bases = ('yolo26n.pt', 'yolo11n.pt') if TEST else ('yolo11m.pt', 'yolo26s.pt', 'yolo11s.pt', 'yolo26m.pt') if NIGHT else ('yolo26s.pt', 'yolo11s.pt')
    if NIGHT:
        for b in bases: YOLO(os.path.join('models', b))                                       # downloads what is missing before waiting
    if not os.path.isdir(OUT): new_photos(wait=NIGHT)
    data = data_file(); size = 320 if TEST else 960; dev = 'cpu' if TEST else 0
    cfg = dict(epochs=1, batch=8, fraction=.1, close_mosaic=0, plots=False) if TEST else dict(epochs=400 if NIGHT else 200, batch=8, close_mosaic=30, patience=120 if NIGHT else 60, plots=True)

    def score(path, sz=size):
        r = YOLO(path).val(data=data, imgsz=sz, device=dev, workers=0, plots=False, verbose=False, project=os.path.join(HERE, 'results'), name='exam', exist_ok=True).box
        return float(r.map50), float(r.mr)

    old, seen = score('models/current.pt', size)
    print(f'\nModel in use now: score {old:.1%}, finds {seen:.0%} on average for each kind of token')
    best = None; trained = []
    # trains several models and keeps the one that does better in the exam photos, which are never used to learn
    for base in bases:
        run = os.path.join(OUT, base[:-3]); last = os.path.join(run, 'weights', 'last.pt'); done = os.path.join(run, 'done.txt')
        if os.path.exists(done): print(f'\n=== {base}: already trained ===')
        else:
            try:
                if os.path.exists(last): print(f'\n=== {base}: going on from where it stopped ==='); YOLO(last).train(resume=True)
                else:
                    print(f'\n=== Training {base} ===')
                    YOLO(os.path.join('models', base)).train(data=data, imgsz=size, device=dev, workers=2, project=OUT, name=base[:-3], exist_ok=True,
                                                              hsv_h=.008, hsv_s=.4, hsv_v=.35, scale=.4, fliplr=.5, **{**cfg, **({'batch': 4} if base == 'yolo26m.pt' else {})})   # with 8 it does not fit in 12 GB and gets very slow
            except Exception as e:                                                            # one that fails does not stop the others
                print(f'\n{base} stopped: {type(e).__name__}: {str(e)[:300]}')
                if not os.path.exists(os.path.join(run, 'weights', 'best.pt')): continue
            open(done, 'w').write('ok')
        w = os.path.join(run, 'weights', 'best.pt'); s, r = score(w); print(f'{base}: score {s:.1%}, finds {r:.0%}'); trained.append((base[:-3], w, s, r))
        if best is None or s > best[0]: best = (s, r, w, base)
    if best is None: sys.exit('\nNo model could be trained. Send me a screenshot of this window.')
    save_modes(trained, score, TEST)
    s, r, w, base = best
    if s > old or TEST:
        # end2end=False: the viewer reads every box and separates duplicate rings by itself
        onnx = YOLO(w).export(format='onnx', imgsz=(192, 320) if TEST else (544, 960), opset=17, simplify=False, device='cpu', end2end=False)
        from vision import Vision
        import cv2
        n = len(Vision(onnx).see(cv2.imread(sorted(glob.glob('dataset/images/val/*'))[0])))      # it must open before it replaces the old one
        if TEST: print(f'\nTEST OK. The new model opens and saw {n} boxes. Nothing was replaced.')
        else:
            shutil.copy('model.onnx', 'models/previous.onnx'); shutil.copy('models/current.pt', 'models/previous.pt')
            shutil.copy(onnx, 'model.onnx'); shutil.copy(w, 'models/current.pt')
            print(f'\nDONE. {base} is better ({old:.1%} -> {s:.1%}) and is already in place. Open "2 TOKEN VIEWER.bat" to see it.')
    else: print(f'\nDONE. The new one was not better ({s:.1%} against {old:.1%}), so nothing was changed.')
    if os.path.isdir(OUT):                                                                    # next time it starts from zero
        i = 1
        while os.path.exists(f'{OUT}-{i}'): i += 1
        os.rename(OUT, f'{OUT}-{i}')


if __name__ == '__main__': main()
