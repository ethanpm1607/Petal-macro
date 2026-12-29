# Checks that AI Gather can run on this computer, and picks the mode that fits its graphics card.
import json, os, re, sys, time
os.chdir(os.path.dirname(os.path.abspath(__file__)))
LIMIT = 45                                                      # milliseconds per look: slower than this and it reacts late


def speed(path):
    import numpy as np
    from vision import Vision
    v = Vision(path); im = np.random.default_rng(1).integers(0, 255, (1080, 1920, 3), np.uint8); t = []
    for _ in range(25): a = time.perf_counter(); v.see(im); t.append(time.perf_counter() - a)
    return sorted(t[5:])[10] * 1000, v.using.startswith(('Dml', 'CUDA'))


def need():
    """Says what is already installed. Returns how many things are missing."""
    from importlib import import_module, metadata
    module = {'onnxruntime-directml': 'onnxruntime', 'opencv-python': 'cv2'}; missing = 0
    print('\nLooking at what you already have...')
    for line in open('requirements.txt', encoding='utf-8').read().split():
        name, _, want = line.partition('==')
        try: have = metadata.version(name); import_module(module.get(name, name)); ok = not want or have == want
        except Exception: have = ''; ok = False
        missing += not ok; print(f'  {"OK      " if ok else "MISSING "} {name} {have if ok else want}')
    if not missing: print('Everything is already installed. Nothing to download.')
    return missing


def main():
    import cv2, mss, tkinter                                    # all of them are needed
    print('\nChecking...'); ms = {}; card = False
    for m in ('Precise', 'Fast') + tuple(m for m in ('Balanced', 'Max') if os.path.exists(f'models/modes/{m}.onnx')):
        ms[m], card = speed(f'models/modes/{m}.onnx'); print(f'  OK    {m}: {ms[m]:.0f} ms per look, on the {"graphics card" if card else "processor"}')
    try: score = {m: q['score'] for m, q in json.load(open('models/modes/modes.json')).items()}
    except (OSError, ValueError): score = {}
    mode = max((m for m in ms if ms[m] <= LIMIT), key=lambda m: score.get(m, 0), default='Fast')      # the one that sees best, of the ones that are fast enough here
    json.dump({'best': mode, 'limit': LIMIT, 'ms': {m: round(v) for m, v in ms.items()}}, open('.venv/best.json', 'w'))      # the AI Gather tab shows it
    ini = os.path.join('..', 'settings', 'ai_gather.ini')
    if os.path.exists(ini) and 'keep' not in sys.argv:                # a repair keeps the mode the person chose
        t = open(ini, encoding='utf-8', newline='').read()
        t = re.sub(r'(?m)^mode=[^\r\n]*', 'mode=' + mode, t) if re.search(r'(?m)^mode=', t) else t.rstrip() + f'\r\nmode={mode}\r\n'
        open(ini, 'w', encoding='utf-8', newline='').write(t)
    print(f'\nREADY. Mode for this computer: {mode}.')
    if ms[mode] > 90: print('This computer is slow for the AI. In the AI Gather tab you can turn it off and use the normal patterns.')


if sys.argv[1:] == ['need']: sys.exit(1 if need() else 0)
try: main()
except Exception as e: print(f'  FAIL  {type(e).__name__}: {str(e)[:400]}'); sys.exit(1)
