# AI Gather - the diary: what it saw and where it walked, to see later what to improve (report.py reads it). License GPL-3.0.
# It only writes if the folder stats\gather exists. Everything stays on this PC. The photos can show the chat: do not share them.
import json, math, os, queue, re, threading, time
import numpy as np

EVERY, PHOTO, LIMIT = .5, 15, 500 * 1024 * 1024                                            # seconds between lines, seconds between photos, bytes in total
OWN = re.compile(r'^\d{4}-\d\d-\d\d( \d\d\.\d\d\.\d\d\.jpg|\.jsonl)$')                     # the files it made: it never deletes another one


def clean(folder, limit=LIMIT):
    """Over the limit it deletes the oldest photos, and then the oldest days"""
    f = [(n.endswith('.jsonl'), n, os.path.getsize(os.path.join(folder, n))) for n in os.listdir(folder) if OWN.match(n)]; total = sum(q[2] for q in f)
    for _, n, size in sorted(f):
        if total <= limit: break
        if n[:10] == time.strftime('%Y-%m-%d') and n.endswith('.jsonl'): continue
        os.remove(os.path.join(folder, n)); total -= size


class Journal:
    def __init__(s, folder, clock=time.time):
        s.folder, s.clock = folder, clock; s.on = os.path.isdir(folder); s.lines = []; s.line = s.photo = s.saved = 0; s.sky = None; s.last = []; s.jobs = queue.Queue(4)
        if s.on: threading.Thread(target=s.work, daemon=True).start()

    def work(s):
        """The slow part, apart: the AI does not wait for the disk"""
        import cv2
        cleaned = 0
        while True:
            job = s.jobs.get()
            try:
                if job[0] == 'text':
                    with open(os.path.join(s.folder, job[1]), 'a', encoding='utf-8') as f: f.write(job[2])
                else:
                    im = job[2]; k = min(1, 960 / im.shape[1]); ok, data = cv2.imencode('.jpg', cv2.resize(im, None, fx=k, fy=k, interpolation=cv2.INTER_AREA), [cv2.IMWRITE_JPEG_QUALITY, 70])
                    if ok:
                        with open(os.path.join(s.folder, job[1]), 'wb') as f: f.write(data.tobytes())
                if time.time() - cleaned > 300: cleaned = time.time(); clean(s.folder)
            except Exception: pass                                                           # a full disk or a file in use: that part is lost, the gather goes on
            finally: s.jobs.task_done()

    def push(s, *job):
        try: s.jobs.put_nowait(job); return True
        except queue.Full: return False

    def add(s, **q): s.lines.append(json.dumps(q, separators=(',', ':')))

    def picked(s, goal, x, y, now):
        """The walker got to a token. Its name = the one it was going to, or the closest it saw there"""
        n = goal[0] if goal and math.hypot(goal[1] - x, goal[2] - y) < 1.5 else None
        if not n:
            near = [(math.hypot(q[2] - x, q[3] - y), q[0]) for q in s.last]; n = min(near)[1] if near and min(near)[0] < 1.5 else '?'
        s.add(k='p', t=round(now, 2), n=n, x=round(x, 2), y=round(y, 2))

    def balloons(s, points, cam, px, py, W, H, up):
        """-> how many points of balloon there are, their middle (tiles from the sprinkler) and how far the player is from being under one"""
        xs, ys = points
        if len(xs) < 25: s.sky = None; return
        x, y = cam.ground(xs, ys, up, W, H); d = np.hypot(x, y); m = np.hypot(x + px, y + py) < 9
        s.sky = [int(m.sum()), round(float(np.median(x[m])) + px, 2), round(float(np.median(y[m])) + py, 2), round(float(np.partition(d[m], 12)[12]), 2)] if m.sum() >= 25 else None

    def see(s, im, now, px, py, speed, zone, turn, tokens, goal, rest, lost, ms):
        """Once for each answer of the AI. tokens [(name, conf, right, forward, duplicated)] from the player"""
        s.last = [(n, c, px + x, py + y, d) for n, c, x, y, d in tokens]
        if now - s.line >= EVERY:
            s.line = now
            s.add(k='s', t=round(now, 2), x=round(px, 2), y=round(py, 2), v=round(speed, 1), z=zone, a=turn, g=goal and [goal[0], round(goal[1], 2), round(goal[2], 2)], r=[round(q, 2) for q in rest], b=s.sky,
                  o=[[n, round(c * 100), round(x, 1), round(y, 1), int(bool(d))] for n, c, x, y, d in s.last if math.hypot(x, y) < 14][:60], u=lost, ms=round(ms, 1))
        if now - s.photo >= PHOTO:
            name = time.strftime('%Y-%m-%d %H.%M.%S.jpg', time.localtime(now))
            if s.push('photo', name, im): s.photo = now; s.add(k='i', t=round(now, 2), f=name)
        if s.lines and (now - s.saved > 5 or len(s.lines) > 200): s.save(now)

    def save(s, now):
        if s.lines and s.push('text', time.strftime('%Y-%m-%d.jsonl', time.localtime(now)), '\n'.join(s.lines) + '\n'): s.lines = []; s.saved = now
        if len(s.lines) > 2000: s.lines = s.lines[-1000:]
