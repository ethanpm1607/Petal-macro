# AI Gather - the eyes of the macro. Natro starts it by itself: it looks at the game and says which token to walk to.
# It never touches the keyboard or the mouse: Natro does the walking. License GPL-3.0.
import argparse, configparser, json, math, os, struct, sys, time
from concurrent.futures import ThreadPoolExecutor
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
TAG, SIZE = 'Local\\PetalAIGather', 256
# places in the shared memory (whole numbers of 4 bytes). ai_walk.ahk and ai_gather.ahk use the same list
MAGIC, BEAT, STATE, FPS, MS, CAMERA, MODE, SEEN = range(8)
ASK, PX, PY, XMIN, XMAX, YMIN, YMAX, ORDER, TURN, ARRIVED, SPEED, OWNER, TILT, FAR, SHIFT, CORNER = range(16, 32)
ANS, HAS, DX, DY, WAIT, LOCATED, FIXX, FIXY = range(32, 40)
NAME = 40 * 4                                                                              # 24 letters: places 40 to 45
NEXT, NEXTX, NEXTY, PICKX, PICKY, RESTX, RESTY = 46, 47, 48, 50, 51, 52, 53
STARTING, READY, NO_GAME, FAILED = 0, 1, 2, 3
MODES = ('Fast', 'Balanced', 'Precise', 'Max')

VALUES = {
    'blue': {'Token Link': 10, 'Baby Love': 9, 'Inspire': 9, 'Surprise Party': 9, 'Bear Morph': 9, 'Blue Boost': 8, 'Focus': 7, 'Melody': 7,
             'Summon Frog': 6, 'Inflate Balloons': 6, 'Haste': 5, 'Blue Bomb': 5, 'Bomb': 5, 'Festive blessing': 5, 'Festive Mark': 5, 'Item': 2, 'Dupe Link': 10, 'Bomb red': 3, 'puppy ball': 3,
             'Gold Bubble': 8, 'Blue Bubble': 5, 'Honey': 2, 'Blueberry': 2, 'Treat': 2, 'Other': 1, 'bloom': 0, 'Pollen Mark': 0, 'Honey Mark': 0},
    'red': {'Token Link': 10, 'Target Practice': 10, 'Inspire': 9, 'Red Boost': 8, 'Focus': 8, 'Melody': 8, 'Baby Love': 8, 'Bear Morph': 8,
            'Surprise Party': 8, 'Bomb red': 5, 'Haste': 5, 'Bomb': 4, 'Festive blessing': 5, 'Festive Mark': 5, 'Item': 2, 'Dupe Link': 10, 'puppy ball': 3, 'Gold Bubble': 5, 'Blue Bubble': 2, 'Honey': 2, 'Treat': 2, 'Other': 1,
            'Blueberry': 1, 'Blue Boost': 2, 'Blue Bomb': 2, 'Summon Frog': 3, 'Inflate Balloons': 3, 'bloom': 0, 'Pollen Mark': 0, 'Honey Mark': 0}}
# the ten values you can change in the macro (AI Gather > Tokens)
EDIT = {'b': ['Token Link', 'Baby Love', 'Inspire', 'Surprise Party', 'Bear Morph', 'Blue Boost', 'Focus', 'Melody', 'Haste', 'Honey'],
        'r': ['Token Link', 'Target Practice', 'Inspire', 'Red Boost', 'Focus', 'Melody', 'Baby Love', 'Bear Morph', 'Haste', 'Honey']}


class Camera:
    """Fixed camera: the macro always sets the same tilt. The distance comes from the size of the tokens, so a wall that pushes the camera does not fool it."""
    FOV = math.radians(70); TOKEN = 3.8; UP = 3.0; HEAD = 4.5   # studs
    SIDE = 1.75 / 4                                                                       # with shift lock Roblox moves the camera 1.75 studs to the right
    def __init__(s): s.fixed = False; s.side = 0.0; s.set(40, 54.5)
    def set(s, tilt, far):
        """The camera the macro has just put: degrees, and about how far (studs)"""
        s.now = (tilt, far); s.tilt = math.radians(tilt); s.high = s.HEAD + far * math.sin(s.tilt); s.seen = []; s.far = far

    def look(s, boxes, W, H, now):
        """boxes [(name, conf, x, y, w, h)] in pixels -> [(name, conf, right, forward, duplicated)] in tiles from the player"""
        from brain import split_duplicates
        f = H / 2 / math.tan(s.FOV / 2); c, n = math.cos(s.tilt), math.sin(s.tilt); size = {(b[0], b[2], b[3]): max(b[4], b[5]) for b in boxes}; todo = []
        for name, conf, x, y, ring in split_duplicates(boxes):
            u, v = (x - W / 2) / f, (y - H / 2) / f; k = n + v * c; px = size.get((name, x, y)) or (ring and max(ring[4], ring[5]) * .72) or 0
            whole = px and x - px / 2 > 4 and x + px / 2 < W - 4 and y - px / 2 > 4 and y + px / 2 < H - 4
            if whole and k > .12 and px > 14: s.seen.append((now, f * s.TOKEN * k / px + s.UP))
            todo.append((name, conf, u, v, k, px, ring is not None))
        s.seen = [q for q in s.seen if now - q[0] < 2.5][-60:]
        if s.fixed: s.high = s.HEAD + s.far * n                                            # nothing behind the camera there, so it is always at the same distance
        elif len(s.seen) >= 3: s.high += .5 * (min(s.HEAD + 60 * n, max(s.HEAD + 5 * n, float(np.median([q[1] for q in s.seen])))) - s.high)
        back = (s.high - s.HEAD) / n; out = []
        for name, conf, u, v, k, px, dup in todo:
            t = (s.high - s.UP) / k if k > .15 else f * s.TOKEN / px if px else 0
            if t > 0: out.append((name, conf, t * u / 4 + s.side, (t * (c - v * n) - back * c) / 4, dup))
        return out
    def ground(s, x, y, up, W, H):
        """A point of the screen that is up studs high -> (right, forward) in tiles from the player"""
        f = H / 2 / math.tan(s.FOV / 2); c, n = math.cos(s.tilt), math.sin(s.tilt); u, v = (x - W / 2) / f, (y - H / 2) / f; k = np.maximum(n + v * c, .15); t = np.maximum(s.high - up, 1) / k
        return t * u / 4 + s.side, (t * (c - v * n) - (s.high - s.HEAD) / n * c) / 4
    distance = property(lambda s: (s.high - s.HEAD) / math.sin(s.tilt))


class Corner:
    """Where the player is, from the two edges of the field he has behind him (Pine Tree, lower right: grass outside, flowers inside).
    So it stays in its place even when the sprinkler is covered."""
    S = 6; E = (-16, 14); N = (-14, 18); OUT = 4                                           # tiles around the player, to the east and to the north. OUT = how far out of the field it can still find the way back
    def __init__(s): s.key = None; s.errors = [[], []]; s.far = [[], []]; s.seen = [0, 0]; s.lost = 0

    def setup(s, W, H, tilt, far, turn):
        f = H / 2 / math.tan(Camera.FOV / 2); T = math.radians(tilt); c, n = math.cos(T), math.sin(T); h = Camera.HEAD + far * n; b = far * c; q = turn
        e, m = np.meshgrid((np.arange((s.E[1] - s.E[0]) * s.S) / s.S + s.E[0]) * 4, (np.arange((s.N[1] - s.N[0]) * s.S) / s.S + s.N[0]) * 4)
        r = e * math.cos(q) + m * math.sin(q); w = -e * math.sin(q) + m * math.cos(q); z = (w + b) * c + h * n; y = np.maximum(z, 1); u = W / 2 + f * r / y; v = H / 2 + f * (h * c - (w + b) * n) / y
        s.a, s.b = u.astype(np.float32), v.astype(np.float32); s.ok = ((u > 2) & (u < W - 3) & (v > H * .12) & (v < H * .80) & (z > 8)).astype(np.float32)

    def find(s, im, near=(None, None)): return s.looks(im, [near])[0]

    def looks(s, im, nears):
        """For each near -> [(tiles to the east edge, sure), (tiles to the south edge, sure)]. near = where each one should be, or None. Less than 0 = the player is out of the field"""
        import cv2
        p = cv2.remap(cv2.blur(im, (3, 3)), s.a, s.b, cv2.INTER_LINEAR).astype(np.float32); B, G, R = p[..., 0], p[..., 1], p[..., 2]; k = s.S; L = 10 * k; d = int(.75 * k) + 1
        grass = np.clip((G - 1.25 * B) / (G + 12) * 3, 0, 1) * np.clip((G / (R + 1) - 1.1) * 6, 0, 1)                      # green, with less blue than the field
        grass = np.maximum(grass, np.clip(np.minimum(G - B, G - R) / 12, 0, 1) * np.clip((G - 165) / 40, 0, 1))           # the sun leaves it almost white
        top = p.max(2); tint = (top - p.min(2)) / (top + 1)                                # Beesmas: snow around the field. White by day, gray by night, light blue under a ring
        grass = np.maximum(grass, np.clip((np.where((B > 215) & (G > 215), .85, .2) - tint) * 10, 0, 1) * np.clip((top - 75) / 30, 0, 1))
        ball = ((B > 1.4 * G) & (B > 1.6 * R) & (B > 70)) | ((R > 1.4 * B) & (R > 1.05 * G) & (G > 1.15 * B) & (R > 110))      # a balloon hides what is behind it: its own border is not the one of the field
        ball = cv2.dilate(cv2.morphologyEx(cv2.medianBlur(ball.astype(np.uint8), 5), cv2.MORPH_OPEN, np.ones((9, 9), np.uint8)), np.ones((7, 7), np.uint8)); ok = s.ok * (1 - ball)
        rough = np.abs(p - cv2.blur(p, (5, 5))).max(2) / (p.max(2) + 25); flat = np.clip(1.25 - cv2.blur(rough, (5, 5)) * 14, 0, 1)   # the grass is smooth, the flowers are not
        soft = cv2.blur(G, (5, 5)); dark = np.clip((soft - G) / (soft + 12) * 3, 0, 1) * ok; g = grass * flat * ok      # the field has a dark border
        def box(x, wide): return cv2.blur(x, (k, 1) if wide else (1, k), borderType=cv2.BORDER_CONSTANT)
        def move(x, y, z): return np.roll(np.roll(x, y, 0), z, 1)
        def step(i, o, a, b): m = (move(o, *a) > .9) & (move(o, *b) > .9); return np.clip(move(i, *a) - move(i, *b), -.5, 1) * m, m.astype(np.float32)
        def up(x): c = np.cumsum(x, 0); c = np.vstack([c, np.repeat(c[-1:], L, 0)]); return c[L:] - c[:-L]
        def left(x): c = np.hstack([np.zeros((x.shape[0], L)), np.cumsum(x, 1)]); return c[:, L:] - c[:, :-L]
        east, em = step(box(g, 1), box(ok, 1), (0, -d), (0, d)); south, sm = step(box(g, 0), box(ok, 0), (d, 0), (-d, 0)); am, bm = up(em), left(sm)
        a = up(east + .5 * dark * em) / np.maximum(am, 3 * k) * np.minimum(1, am / (4 * k)); b = left(south + .5 * dark * sm) / np.maximum(bm, 3 * k) * np.minimum(1, bm / (4 * k)); q = a + b
        y0, x0 = -s.N[0] * k, -s.E[0] * k; lo = lambda v: max(0, int(v)); out = []           # the place of the player in this map
        for near in nears:
            (e, w), (m, z) = ((5, s.OUT + 5) if v is None else (v, 3) for v in near)
            Y0, Y1, X0, X1 = lo(y0 - (m + z) * k), lo(y0 - (m - z) * k) + 1, lo(x0 + (e - w) * k), lo(x0 + (e + w) * k) + 1; r = q[Y0:Y1, X0:X1]
            if not r.size: out.append([(0, False), (0, False)]); continue
            y, x = np.unravel_index(int(np.argmax(r)), r.shape); y += Y0; x += X0; two = []
            for line, at, best, old, v in ((a[y, X0:X1].copy(), x - X0, a[y, x], near[0], (x - x0) / k), (b[Y0:Y1, x].copy(), y - Y0, b[y, x], near[1], (y0 - y) / k)):
                line[lo(at - 7):at + 8] = -9; hard = old is None                              # sure = clear, and much better than any other place
                two.append((v - .25, bool(best >= (.9 if hard else .7) and best - line.max() >= (.45 if hard else .3) and v > -s.OUT)))
            out.append(two)
        return out

    def margin(s, now):
        """Tiles to stay away from each edge (east, south) when it has not seen that one for a while"""
        return [min(1.2, max(0, now - v - 1.5)) for v in s.seen]

    def fix(s, im, home, px, py, turn, tilt, far, side, now, speed=8):
        """How wrong the walker is about where it is (right, forward, in tiles) or None. home = tiles from the place it stays in to each edge"""
        H, W = im.shape[:2]; key = (W, H, tilt, far, round(turn, 2))
        if key != s.key: s.key = key; s.setup(W, H, tilt, far, turn)
        ca, sa = math.cos(turn), math.sin(turn); fx, fy = px + side, py; want = (home[0] - (fx * ca - fy * sa), home[1] + (fx * sa + fy * ca))
        lost = [now - v > 2 for v in s.seen]; r = s.looks(im, [[want[i] if now - s.seen[i] < 3 else None for i in (0, 1)]] + ([(None, None)] if any(lost) else [])); wide = r[-1]; r = r[0]; move = [0.0, 0.0]
        for i in (0, 1):                                                                     # each edge on its own: one can be covered
            s.errors[i] = [q for q in s.errors[i] if now - q[0] < 1][-6:]; s.far[i] = [q for q in s.far[i] if now - q[0] < 2][-12:]
            if lost[i] and wide[i][1]:                                                       # not seen for 2 s: it looks for it in the whole picture, also from out of the field. Far from where it should be, it has to see it there 4 times
                s.far[i].append((now, wide[i][0] - want[i])); v = [q[1] for q in s.far[i]]; mid = float(np.median(v))
                if sum(abs(q - mid) < .5 + .03 * speed for q in v) >= (4 if abs(mid) > 1.2 else 2): move[i] = max(-4.0, min(4.0, mid)); s.far[i] = []; s.errors[i] = []; s.lost = s.seen[i] = now
                continue
            if now - s.seen[i] >= 3 or not r[i][1] or r[i][0] <= -.7: continue
            s.lost = s.seen[i] = now; s.errors[i].append((now, r[i][0] - want[i])); v = [q[1] for q in s.errors[i]]; mid = float(np.median(v))
            if sum(abs(q - mid) < .6 for q in v) >= 3: move[i] = max(-2.0, min(2.0, mid)); s.errors[i] = []
        if move == [0.0, 0.0]: return None
        x, y = -move[0], move[1]; return x * ca + y * sa, -x * sa + y * ca


class Balls:
    """The bubbles (you pop them by touching them) and the balloons (it rests under them). By color, so it needs no training."""
    BUBBLE, BALLOON, RADIUS = 7.0, 15.0, 5.5                                                 # how high the middle of each one is, and how big a bubble is, in studs
    def __init__(s): s.rest = None
    def see(s, im, cam=None):
        """-> bubbles [(name, x, y)] and the balloons as points (xs, ys), in pixels"""
        import cv2
        H, W = im.shape[:2]; k = 480 / W; a = cv2.resize(im, None, fx=k, fy=k, interpolation=cv2.INTER_AREA); h = a.shape[0]; hsv = cv2.cvtColor(a, cv2.COLOR_BGR2HSV); q = a.astype(np.int16); B, G, R = q[..., 0], q[..., 1], q[..., 2]; hue, sat, val = hsv[..., 0], hsv[..., 1], hsv[..., 2]
        round_ = lambda n: cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (n, n)); out = []; f = 240 / math.tan(Camera.FOV / 2) * H / W; cam = cam or Camera(); c, n = math.cos(cam.tilt), math.sin(cam.tilt)
        label = cv2.morphologyEx(((hue >= 50) & (hue <= 88) & (sat > 130) & (val > 45)).astype(np.uint8), cv2.MORPH_OPEN, np.ones((2, 5), np.uint8))      # each balloon has a green sign in its middle. A bubble does not
        gray = q.max(2).astype(np.float32); rough = np.abs(gray - cv2.blur(gray, (5, 5)))                            # how much detail there is: none on a wall or on the ring of the floor
        for name, m in (('Blue Bubble', (hue >= 84) & (hue <= 105) & (sat > 55) & (sat < 190) & (val > 80) & (B - R > 22)), ('Gold Bubble', (hue >= 22) & (hue <= 38) & (sat > 75) & (val > 95) & (R - B > 40))):
            m = m.astype(np.uint8) * 255; m[:int(h * .12)] = 0; m[int(h * .86):] = 0; m[int(h * .6):, 384:] = 0; m = cv2.morphologyEx(cv2.medianBlur(m, 5), cv2.MORPH_CLOSE, round_(5)); m = cv2.morphologyEx(m, cv2.MORPH_OPEN, round_(11)); d = cv2.distanceTransform(m, cv2.DIST_L2, 5)
            for _ in range(8):
                _, v, _, (x, y) = cv2.minMaxLoc(d)
                if v < 7: break
                Y, X = np.ogrid[:h, :480]; D = np.hypot(X - x, Y - y); r = v * 1.08; d[D < r * 1.2] = 0; z = max(n + (y - h / 2) / f * c, .15); z = (cam.high - s.BUBBLE) / z; big = f * s.RADIUS / z     # how big a bubble looks there
                if not .5 < r / big < 1.6 or math.hypot(*[float(v) for v in cam.ground(x, y, s.BUBBLE, 480, h)]) > 8: continue
                on = m > 0; inside = D < big * .6; lab = cv2.cvtColor(a[None, inside], cv2.COLOR_BGR2LAB)[0]; detail = rough[inside].mean()
                if on[D < r].mean() < .8 or detail < 3: continue
                if name[0] == 'B' and (detail > 10 or np.median(hue[inside]) < 91): continue             # a blue bubble is smooth
                if name[0] == 'G' and (label[D < r * 1.3].sum() > 8 or np.median(hue[inside]) < 25 or np.median(lab[:, 2]) < 167 or np.median(val[inside]) < 172): continue     # a gold one is more yellow and lighter than a gold balloon
                Y, X = np.nonzero((D > r * 1.2) & (D < r * 1.55)); side = (np.arctan2(Y - y, X - x) * 4 / math.pi + 4).astype(int) % 8; full = [on[Y[side == i], X[side == i]].mean() if (side == i).any() else 0 for i in range(8)]
                if sum(q > .6 for q in full) > 2: continue                                       # a piece of something longer, like the light blue ring on the floor
                out.append((name, x / k, y / k))
        m = np.zeros((h, 480), np.uint8)
        for one in ((hue >= 107) & (hue <= 124) & (sat > 115) & (val > 70), (hue >= 16) & (hue <= 25) & (sat > 75) & (val > 75)):                # blue, and gold. By night they are darker, and over the snow lighter
            one = cv2.morphologyEx(one.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8)); m |= cv2.morphologyEx(one, cv2.MORPH_OPEN, round_(15))
        m[:int(h * .1)] = 0; m[int(h * .8):] = 0; m[int(h * .55):, 384:] = 0                     # the messages and the pumpkins are there
        ys, xs = np.nonzero(m[::3, ::3]); return out, (xs * 3 / k, ys * 3 / k)

    def under(s, points, cam, px, py, box, turn, W, H, far):
        """The place to wait in: under the balloons, but never more than far tiles from its spot"""
        xs, ys = points; ca, sa = math.cos(turn), math.sin(turn)
        if len(xs) >= 25:
            x, y = cam.ground(xs, ys, s.BALLOON, W, H); x = x + px; y = y + py; u, w = x * ca - y * sa, x * sa + y * ca
            m = (u > box[0]) & (u < box[1] + 1) & (w > box[2] - 1) & (w < box[3]) & (np.hypot(x, y) < 9)
            if m.sum() >= 25:
                x, y = float(np.median(x[m])), float(np.median(y[m])); d = math.hypot(x, y); z = min(1, far / d) if d else 1; x, y = x * z, y * z
                s.rest = (x, y) if s.rest is None else (s.rest[0] * .93 + x * .07, s.rest[1] * .93 + y * .07)
        return s.rest or (0.0, 0.0)


class Picker:
    """Chooses the token and keeps to it until it is picked, so it does not hesitate between two."""
    DUP = 1.1
    AIM = .3                                                                                 # tiles: it goes a bit further up than where it sees the token. Without this it stops too low, and the token only touches the backpack
    KEEP = .5                                                                                # seconds it remembers the token it is going to, when a number or a balloon covers it
    def __init__(s): s.values = dict(VALUES['blue']); s.leash = 4.0; s.conf = .4; s.after = None; s.forget()
    def forget(s): s.goal = None; s.since = 0; s.skip = []; s.mem = None

    def arrived(s, x, y, now):
        s.skip.append((x, y, now + (3 if s.goal and 'Bubble' in s.goal[0] else 1.5))); s.goal = None

    def shift(s, x, y):
        """It was not where it thought: what it remembers moves too"""
        s.skip = [(a + x, b + y, t) for a, b, t in s.skip]; s.goal = s.goal and (s.goal[0], s.goal[1] + x, s.goal[2] + y)

    def choose(s, tokens, px, py, box, turn, speed, now):
        """tokens from Camera.look; px, py = where the player is, in tiles from the sprinkler. Returns (name, dx, dy, wait) or None.
        after = where to go when that one is picked, so it does not stop"""
        s.after = None; s.skip = [q for q in s.skip if q[2] > now]; ca, sa = math.cos(turn), math.sin(turn); c = []
        for n, conf, dx, dy, dup in tokens:
            v = s.values.get(n, 1); dy += 0 if 'Bubble' in n else s.AIM
            if dup and n in ('Honey Mark', 'Pollen Mark'): v = 4                                # on a stick it is already placed; in a ring it is a token
            if n == 'Dupe Link': v = min(18, 4 + 3 * sum(1 for q in tokens if q[4] and q[1] >= s.conf and q[0] != n))   # it collects every duplicated token at once: worth more with more of them around
            if v <= 0 or conf < s.conf: continue
            hx, hy = px + dx, py + dy; wx, wy = hx * ca - hy * sa, hx * sa + hy * ca            # from the camera to the field
            link = n == 'Token Link' and v >= 8                                                 # it brings every token around: worth going a bit out of the zone
            if math.hypot(hx, hy) > s.leash + (2.5 if link else 0): continue
            ix, iy = max(box[0], min(box[1], wx)), max(box[2], min(box[3], wy)); out = math.hypot(ix - wx, iy - wy)
            if out > (1.6 if 'Bubble' in n else .8): continue
            if out: hx, hy = ix * ca + iy * sa, -ix * sa + iy * ca; dx, dy = hx - px, hy - py      # it touches it from inside: it never leaves the field
            if any(math.hypot(hx - a, hy - b) < .8 for a, b, _ in s.skip): continue
            c.append((n, conf, dx, dy, dup, v))
        old = None
        if s.goal and s.mem and now - s.mem[0] < s.KEEP and not any(t[0] == s.goal[0] and math.hypot(px + t[2] - s.goal[1], py + t[3] - s.goal[2]) < 1.5 for t in c):
            x, y = s.goal[1] - px, s.goal[2] - py                                               # it does not see its token now. From close it was probably picked
            if math.hypot(x, y) > 1: old = (s.goal[0], s.mem[1], x, y, s.mem[2], s.mem[3]); c.append(old)
        if s.goal and now - s.since > 3.5: s.skip.append((*s.goal[1:], now + 2.5)); s.goal = None; return s.choose(tokens, px, py, box, turn, speed, now)
        if not c: return None
        links = [t for t in c if t[0] == 'Token Link' and t[5] >= 8]                            # a Token Link goes first, whatever is closer
        if links: c = links
        def score(t):
            near = sum(o[5] * o[1] for o in c if o is not t and math.hypot(o[2] - t[2], o[3] - t[3]) < 2)
            back = max(0, math.hypot(px + t[2], py + t[3]) - 2) / speed                         # it has to come back: it stays around its spot and goes far only for good tokens
            q = (t[5] * t[1] + .15 * near) / (.3 + math.hypot(t[2], t[3]) / speed + .7 * back + (s.DUP if t[4] else 0))
            return q * 1.5 if s.goal and t[0] == s.goal[0] and math.hypot(px + t[2] - s.goal[1], py + t[3] - s.goal[2]) < 1.5 else q
        t = max(c, key=score); n, _, dx, dy, dup, _ = t; g = (n, px + dx, py + dy)
        if t is not old: s.mem = (now, t[1], dup, t[5])
        if not s.goal or g[0] != s.goal[0] or math.hypot(g[1] - s.goal[1], g[2] - s.goal[2]) > 1.5: s.since = now
        s.goal = g; rest = [t for t in c if math.hypot(t[2] - dx, t[3] - dy) > .9]
        if rest: b = max(rest, key=lambda t: t[5] * t[1] / (.3 + math.hypot(t[2] - dx, t[3] - dy) / speed + .7 * max(0, math.hypot(px + t[2], py + t[3]) - 2) / speed)); s.after = b[2], b[3]
        return n, dx, dy, s.DUP if dup else 0.0


class Settings:
    def __init__(s, path): s.path = path; s.stamp = None; s.mode = 'Precise'; s.values = dict(VALUES['blue']); s.leash = 4.0
    def fresh(s):
        """True if the file changed since the last time"""
        try: t = os.path.getmtime(s.path)
        except OSError: t = 0
        if t == s.stamp: return False
        s.stamp = t; c = configparser.ConfigParser(interpolation=None, strict=False)
        try:
            raw = open(s.path, 'rb').read(); c.read_string(raw.decode('utf-16' if raw[:2] in (b'\xff\xfe', b'\xfe\xff') else 'utf-8-sig', 'replace'))
        except (OSError, configparser.Error): pass
        q = dict(c['AI']) if c.has_section('AI') else {}; hive = 'red' if q.get('hive') == 'red' else 'blue'; s.values = dict(VALUES[hive])
        for i, n in enumerate(EDIT[hive[0]]):
            v = q.get(f'{hive[0]}{i}', '')
            if v.isdigit(): s.values[n] = int(v)
        s.leash = float(q['zone']) if q.get('zone', '').isdigit() else 4.0; s.mode = q.get('mode') if q.get('mode') in MODES else 'Precise'
        return True


def model_for(mode):
    f = os.path.join(HERE, 'models', 'modes', mode + '.onnx')
    return f if os.path.exists(f) else os.path.join(HERE, 'model.onnx')                       # before the modes are trained there is only one


class Server:
    """mem: 256 bytes. grab() -> BGR image of the game or None. load(path) -> something with .see(image)"""
    def __init__(s, mem, ini, grab, load, tick, clock=time.time):
        s.m, s.grab, s.load, s.tick, s.clock = mem, grab, load, tick, clock; s.set = Settings(ini); s.cam, s.pick, s.corner, s.balls = Camera(), Picker(), Corner(), Balls(); s.eyes = None; s.file = None; s.fps = 0; s.last = 0; s.here = 0; s.busy = 0; s.gone = 0; s.count = 0; s.found = []
        s.log = None; s.side = ThreadPoolExecutor(1)                                        # the edges or the balloons are found at the same time as the tokens
        try:
            from journal import Journal
            s.log = Journal(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(ini))), 'stats', 'gather'), clock) if ini else None
            if s.log and not s.log.on: s.log = None
        except Exception: pass                                                                # without the diary it gathers the same
        for i in range(64):
            if i != OWNER: s.put(i, 0)
        s.put(MAGIC, 0x4149)
    def put(s, i, v): s.m[i * 4:i * 4 + 4] = struct.pack('<i', int(v))
    def get(s, i): return struct.unpack('<i', s.m[i * 4:i * 4 + 4])[0]

    def note(s, what, *a):
        """The diary (journal.py). If it fails it is turned off: it never stops the gather"""
        if not s.log: return
        try: getattr(s.log, what)(*a)
        except Exception: s.log = None

    def step(s):
        """One turn. Returns the seconds to rest."""
        now = s.clock(); s.put(BEAT, s.tick() & 0x7fffffff)
        if now - s.last > 1:
            s.last = now
            if s.set.fresh():
                s.pick.values, s.pick.leash = s.set.values, s.set.leash; s.put(MODE, MODES.index(s.set.mode)); f = model_for(s.set.mode)
                if f != s.file:
                    s.put(STATE, STARTING); s.eyes = s.load(f); s.file = f; s.eyes.see(np.zeros((1009, 1920, 3), np.uint8)); s.put(STATE, READY)
        a = s.get(ASK)
        if a == s.get(ANS):
            if s.get(STATE) == NO_GAME and now - s.gone > 1:                                 # nobody asks while there is no game: look by itself, so it is ready when Roblox is back
                s.gone = now
                if s.grab() is not None: s.put(STATE, READY)
            if s.log and s.log.lines and now - s.busy > 3: s.note('save', now)
            return .002 if now - s.busy < 2 else .02
        s.busy = now; t0 = time.perf_counter(); im = s.grab()
        if im is None: s.put(STATE, NO_GAME); s.put(HAS, 0); s.put(FIXX, 0); s.put(FIXY, 0); s.put(ANS, a); return .2      # no picture, no correction: ai_walk.ahk adds it on every answer
        s.put(STATE, READY); H, W = im.shape[:2]; px, py = s.get(PX) / 1000, s.get(PY) / 1000
        if s.get(ARRIVED) != s.here:
            s.here = s.get(ARRIVED)
            if s.here: s.note('picked', s.pick.goal, s.get(PICKX) / 1000, s.get(PICKY) / 1000, now)
            if s.here: s.pick.arrived(s.get(PICKX) / 1000, s.get(PICKY) / 1000, now)
            else: s.pick.forget(); s.balls.rest = None; s.found = []
        look = (s.get(TILT), s.get(FAR) / 10)
        if look[0] and look != s.cam.now: s.cam.set(*look)
        s.cam.side = s.cam.SIDE if s.get(SHIFT) else 0.0; k = s.get(CORNER); s.cam.fixed = k > 0; turn = math.radians(s.get(TURN)); s.put(FIXX, 0); s.put(FIXY, 0); s.count += 1
        edges = k > 0 and s.count % 2                                                        # one look for the edges, one for bubbles and balloons: it answers sooner
        job = s.side.submit(s.corner.fix, im, (k // 10000 / 100, k % 10000 / 100), px, py, turn, *s.cam.now, s.cam.side, now, max(3, s.get(SPEED) / 100 / 4)) if edges else s.side.submit(s.balls.see, im, s.cam)
        boxes = s.eyes.see(im); r = job.result()
        if edges:
            old = now - min(s.corner.seen)                                                   # the edge it saw longest ago: with only one of them the other direction is not corrected, and it needs the sprinkler
            if s.corner.lost == now and old < 8: s.put(LOCATED, (s.tick() - int(old * 1000)) & 0x7fffffff)
            if r: s.put(FIXX, r[0] * 1000); s.put(FIXY, r[1] * 1000); px += r[0]; py += r[1]; s.pick.shift(*r); s.found = [(n, x + r[0], y + r[1]) for n, x, y in s.found]
        boxes = [b for b in boxes if b[3] > H * .105]; tokens = s.cam.look(boxes, W, H, now); box = [s.get(i) / 1000 for i in (XMIN, XMAX, YMIN, YMAX)]     # above that line there are only buffs and menus
        if not edges:
            balls, balloons = r; s.note('balloons', balloons, s.cam, px, py, W, H, s.balls.BALLOON); s.found = [(n, px + q[0], py + q[1]) for n, q in ((n, [float(v) for v in s.cam.ground(x, y, s.balls.BUBBLE, W, H)]) for n, x, y in balls)]
            rest = s.balls.under(balloons, s.cam, px, py, box, turn, W, H, min(2, s.pick.leash / 2)); s.put(RESTX, rest[0] * 1000); s.put(RESTY, rest[1] * 1000)
        tokens += [(n, .9, x - px, y - py, False) for n, x, y in s.found]
        if k > 0: m = s.corner.margin(now); box = [box[0], box[1] - m[0], box[2] + m[1], box[3]]
        e = s.pick.choose(tokens, px, py, box, turn, max(3, s.get(SPEED) / 100 / 4), now)
        if e: s.put(DX, e[1] * 1000); s.put(DY, e[2] * 1000); s.put(WAIT, e[3] * 1000); s.m[NAME:NAME + 24] = e[0].encode()[:23].ljust(24, b'\0')
        z = s.pick.after if e else None; s.put(NEXT, 1 if z else 0); ms = (time.perf_counter() - t0) * 1000
        if z: s.put(NEXTX, z[0] * 1000); s.put(NEXTY, z[1] * 1000)
        s.put(HAS, 1 if e else 0); s.put(SEEN, len(boxes)); s.put(MS, ms * 10); s.put(CAMERA, s.cam.distance * 10); s.fps = .8 * s.fps + .2 * 1000 / max(ms, 1); s.put(FPS, s.fps * 10); s.put(ANS, a)
        s.note('see', im, now, px, py, s.get(SPEED) / 100, s.pick.leash, s.get(TURN), tokens, s.pick.goal, s.balls.rest or (0, 0), round(now - min(s.corner.seen), 1) if k > 0 and min(s.corner.seen) else None, ms)
        return 0


def main():
    p = argparse.ArgumentParser(); p.add_argument('--pid', type=int, default=0); p.add_argument('--ini', default=''); q = p.parse_args(); os.chdir(HERE)
    import ctypes, mmap, traceback
    import mss
    from ctypes import wintypes
    from vision import Vision
    u, k = ctypes.windll.user32, ctypes.windll.kernel32
    try: ctypes.windll.shcore.SetProcessDpiAwareness(2)
    except Exception: u.SetProcessDPIAware()
    u.FindWindowW.restype = wintypes.HWND; k.OpenProcess.restype = wintypes.HANDLE
    mem = mmap.mmap(-1, SIZE, tagname=TAG); mem[OWNER * 4:OWNER * 4 + 4] = struct.pack('<i', os.getpid()); parent = wintypes.HANDLE(k.OpenProcess(0x100000, False, q.pid)) if q.pid else None

    def grab():
        h = u.FindWindowW(None, 'Roblox')
        if not h or u.IsIconic(wintypes.HWND(h)): return None
        r, o = wintypes.RECT(), wintypes.POINT(0, 0); u.GetClientRect(wintypes.HWND(h), ctypes.byref(r)); u.ClientToScreen(wintypes.HWND(h), ctypes.byref(o))
        if r.right < 300 or r.bottom < 200: return None
        try: return np.array(cap.grab({'left': o.x, 'top': o.y, 'width': r.right, 'height': r.bottom}))[:, :, :3]
        except mss.exception.ScreenShotError: return None                                    # Roblox opening or closing, or the screen is locked

    with mss.mss() as cap:
        try:
            s = Server(mem, q.ini, grab, Vision, k.GetTickCount); n = 0
            while True:
                rest = s.step(); n += 1
                if rest: time.sleep(rest)
                if n % 50 == 0 and (s.get(OWNER) != os.getpid() or (parent and k.WaitForSingleObject(parent, 0) == 0)): break   # Petal closed, or a newer one took over
        except Exception:
            mem[STATE * 4:STATE * 4 + 4] = struct.pack('<i', FAILED); open('gather_error.txt', 'w').write(traceback.format_exc()); raise


if __name__ == '__main__': main()
