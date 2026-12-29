# AI Gather - token viewer. It ONLY DRAWS: it never touches the keyboard or the mouse.
#   End = close     F8 = save one photo     F9 = photos by themselves every 3 seconds (on / off)
#   F7 = takes a photo by itself when it sees one of the tokens it knows the least (on / off). Made to be left on all night:
#        up to 60 photos of each one, and one normal photo every 3 minutes
#   Photos are only saved while Roblox is the active window.
#   Photos go to the "photos" folder and are used to train the next model.
import ctypes, os, sys, time, threading
from ctypes import wintypes
from datetime import datetime
import numpy as np
import cv2
import mss
import tkinter as tk
from vision import Vision
from find_rare import brown
from brain import split_duplicates
from gather import Balls, Camera, Picker, Settings, model_for           # the same eyes and the same choice as the macro

HERE = os.path.dirname(os.path.abspath(__file__)); os.chdir(HERE)
u32 = ctypes.windll.user32
try: ctypes.windll.shcore.SetProcessDpiAwareness(2)
except Exception: u32.SetProcessDPIAware()
u32.FindWindowW.restype = wintypes.HWND; u32.GetParent.restype = wintypes.HWND; u32.GetForegroundWindow.restype = wintypes.HWND
for fn in (u32.GetClientRect, u32.ClientToScreen, u32.IsIconic, u32.GetParent): fn.argtypes = None
CLEAR = '#010203'
SET = Settings(os.path.join('..', 'settings', 'ai_gather.ini')); SET.fresh()
RARE = {'Festive Mark', 'puppy ball', 'Bear Morph', 'Inspire', 'Other', 'Item', 'Bomb red', 'Bomb', 'Baby Love', 'Dupe Link', 'Surprise Party', 'Melody'}   # the ones with the fewest photos


class Rare:
    """Decides which photos are worth keeping, so a whole night does not fill the disk"""
    LIMIT, GAP, NORMAL = 60, 25, 180                                                          # photos of each token, seconds between two of the same one, seconds between normal photos
    def __init__(s): s.count = {}; s.last = {}; s.normal = 0
    def want(s, boxes, height, now):
        new = {b[0] for b in boxes if b[0] in RARE and b[1] > .25 and b[3] > height * .105 and s.count.get(b[0], 0) < s.LIMIT and now - s.last.get(b[0], -99) > s.GAP}
        for n in new: s.count[n] = s.count.get(n, 0) + 1; s.last[n] = now
        if new or now - s.normal > s.NORMAL: s.normal = now; return True
        return False


def roblox_area():
    h = u32.FindWindowW(None, 'Roblox')
    if not h or u32.IsIconic(wintypes.HWND(h)): return None
    r, p = wintypes.RECT(), wintypes.POINT(0, 0)
    u32.GetClientRect(wintypes.HWND(h), ctypes.byref(r)); u32.ClientToScreen(wintypes.HWND(h), ctypes.byref(p))
    return (p.x, p.y, r.right, r.bottom) if r.right > 300 and r.bottom > 200 else None


def in_game():
    """True only when Roblox is the active window, so no photo ever shows another window."""
    h = u32.FindWindowW(None, 'Roblox')
    return bool(h) and u32.GetForegroundWindow() == h


def choose(im, boxes, cam, balls, now):
    """What the macro would walk to from here, as if this was its place. -> (name, right, forward, x, y, wait) or None"""
    h, w = im.shape[:2]; boxes = [b for b in boxes if b[3] > h * .105]; tokens = cam.look(boxes, w, h, now); at = {(n, c): (x, y) for n, c, x, y, _ in split_duplicates(boxes)}
    for n, x, y in balls.see(im, cam)[0]:
        dx, dy = (float(v) for v in cam.ground(x, y, balls.BUBBLE, w, h)); q = (n, .9 - len(at) * 1e-6); at[q] = (x, y); tokens.append((*q, dx, dy, False))
    p = Picker(); p.values, p.leash = SET.values, SET.leash; e = p.choose(tokens, 0, 0, (-99, 99, -99, 99), 0, 7.25, now)
    if not e: return None
    t = min((t for t in tokens if t[0] == e[0]), key=lambda t: abs(t[2] - e[1]) + abs(t[3] - e[2])); return (*e[:3], *at[t[:2]], e[3])


class Eye(threading.Thread):
    def __init__(s, v):
        super().__init__(daemon=True); s.v = v; s.data = None; s.end = False; s.photo = False; s.auto = False; s.rare = False; s.saved = 0; s.error = None

    def run(s):
        try: s.loop()
        except Exception as e: s.error = repr(e)

    def loop(s):
        fps = 0; last = 0; rare = Rare(); cam = Camera(); balls = Balls()
        with mss.mss() as cap:
            while not s.end:
                t0 = time.perf_counter(); z = roblox_area()
                if not z: s.data = None; time.sleep(.3); continue
                game = in_game()
                im = np.array(cap.grab({'left': z[0], 'top': z[1], 'width': z[2], 'height': z[3]}))[:, :, :3]
                game = game and in_game()
                if s.photo and not game: s.photo = False
                def save():
                    os.makedirs('photos', exist_ok=True); s.saved += 1
                    cv2.imwrite(datetime.now().strftime('photos/%Y%m%d_%H%M%S_%f')[:-3] + '.jpg', im, [cv2.IMWRITE_JPEG_QUALITY, 95])
                took = game and (s.photo or (s.auto and time.time() - last > 3))
                if took: s.photo = False; last = time.time(); save()
                t1 = time.perf_counter(); boxes = s.v.see(im); ms = (time.perf_counter() - t1) * 1000
                if s.rare and game and time.time() - last > 2:
                    boxes_ = boxes + [('Bear Morph', b[1], *b[2:]) for b in boxes if b[0] == 'Duplicate' and brown(im, (b[2] - b[4]/2, b[3] - b[5]/2, b[2] + b[4]/2, b[3] + b[5]/2)) > .4]
                    if rare.want(boxes_, z[3], time.time()):
                        last = time.time()
                        if not took: save()
                obj = choose(im, boxes, cam, balls, time.time())
                dt = time.perf_counter() - t0; fps = .9 * fps + .1 / max(dt, .001) if fps else 1 / dt
                s.data = (z, boxes, obj, ms, fps); time.sleep(max(0, 1 / 20 - dt))


def main():
    if not os.path.exists(model_for(SET.mode)): sys.exit('The model is missing in this folder.')
    v = Vision(model_for(SET.mode)); eye = Eye(v); eye.start()
    print('Model loaded. Running on:', {'DmlExecutionProvider': 'your graphics card'}.get(v.using, v.using))
    print('Open Roblox in a field.  End = close   F8 = one photo   F9 = automatic photos on/off   F7 = photos of rare tokens on/off')
    print('Hide the chat before you take photos.')
    r = tk.Tk(); r.overrideredirect(True); r.attributes('-topmost', True); r.attributes('-transparentcolor', CLEAR); r.configure(bg=CLEAR)
    c = tk.Canvas(r, bg=CLEAR, highlightthickness=0); c.pack(fill='both', expand=True); r.update()
    h = wintypes.HWND(u32.GetParent(wintypes.HWND(r.winfo_id())) or r.winfo_id())
    u32.SetWindowLongW(h, -20, u32.GetWindowLongW(h, -20) | 0x80000 | 0x20 | 0x80 | 0x8000000)   # clicks go through to the game
    if not u32.SetWindowDisplayAffinity(h, 0x11): print('Note: the boxes may show up in the photos.')
    geo, was = [None], {}

    def paint():
        if u32.GetAsyncKeyState(0x23) & 0x8000 or eye.error:
            eye.end = True
            if eye.error: print('ERROR:', eye.error)
            return r.destroy()
        for k in (0x77, 0x78, 0x76):
            p = bool(u32.GetAsyncKeyState(k) & 0x8000)
            if p and not was.get(k):
                if k == 0x77: eye.photo = True
                elif k == 0x78: eye.auto = not eye.auto; print('Automatic photos:', 'on' if eye.auto else 'off')
                else: eye.rare = not eye.rare; print('Photos of rare tokens:', 'on' if eye.rare else 'off')
            was[k] = p
        c.delete('all'); d = eye.data
        if d:
            z, boxes, obj, ms, fps = d
            if geo[0] != z: r.geometry(f'{z[2]}x{z[3]}+{z[0]}+{z[1]}'); geo[0] = z
            for n, cf, x, y, w, hh in boxes:
                col = '#ff40ff' if n == 'Duplicate' else '#888888' if SET.values.get(n, 1) <= 0 else '#40ff40' if SET.values.get(n, 1) >= 7 else '#ffd040'
                c.create_rectangle(x - w/2, y - hh/2, x + w/2, y + hh/2, outline=col, width=2)
                c.create_text(x - w/2, y + (hh/2 + 8 if n == 'Duplicate' else -hh/2 - 8), text=f'{n} {cf:.0%}', fill=col, anchor='w', font=('Segoe UI', 10, 'bold'))
            t = f'AI Gather (only looks)   {fps:.0f} FPS   {ms:.0f} ms   {len(boxes)} boxes'
            if obj:
                n, dx, dy, x, y, esp = obj
                c.create_line(z[2]/2, z[3]*.56, x, y, fill='#ff3030', width=3, arrow='last')
                t += f'   ->  would go to {n}: {abs(dx):.1f} {"right" if dx > 0 else "left"}, {abs(dy):.1f} {"forward" if dy > 0 else "back"}' + ('  (waits 1 s)' if esp else '')
            if eye.auto or eye.rare or eye.saved: t += f'   photos {eye.saved}' + (' (auto)' if eye.auto else '') + (' (rare tokens)' if eye.rare else '')
            c.create_rectangle(8, z[3] - 34, 16 + 8 * len(t), z[3] - 8, fill='#101010', outline='')
            c.create_text(14, z[3] - 21, text=t, fill='white', anchor='w', font=('Segoe UI', 11, 'bold'))
        r.after(40, paint)
    paint(); r.mainloop()


if __name__ == '__main__': main()
