# AI Gather - the report of the diary (journal.py): how each gather went. "6 GATHER REPORT.bat" opens it. License GPL-3.0.
import glob, html, json, math, os, re, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
STATS = os.path.join(os.path.dirname(HERE), 'stats')
UNDER = 1.0                                                                                 # tiles: this close to the shadow of a balloon counts as under it
NOT = ('Honey Mark', 'Pollen Mark', 'bloom', 'Duplicate', 'Other', '?')
GOOD = ('Token Link', 'Dupe Link', 'Baby Love', 'Inspire', 'Surprise Party', 'Bear Morph', 'Blue Boost', 'Red Boost', 'Target Practice', 'Focus', 'Melody', 'Gold Bubble')


def fields(day):
    """[(time, field)] from the events that the macro saves"""
    out = []
    try: text = open(os.path.join(STATS, day + '.events.txt'), encoding='utf-8', errors='replace').read()
    except OSError: return out
    for h, x in re.findall(r'^(\d\d:\d\d:\d\d)\tGathering: (?!Ended)(.*)$', text, re.M):
        p = [q.strip() for q in x.split(' - ')]; n = next((i for i, q in enumerate(p) if q.startswith('Limit')), 1)
        out.append((time.mktime(time.strptime(day + ' ' + h, '%Y-%m-%d %H:%M:%S')), p[n - 1] + (', boosted' if n > 1 else '')))
    return out


def gathers(rows):
    """The lines, separated: more than 25 seconds without looking = another gather"""
    out, last = [], -99
    for r in rows:
        if r['t'] - last > 25: out.append([])
        out[-1].append(r); last = r['t']
    return [g for g in out if sum(r['k'] == 's' for r in g) >= 20]


def tracks(g):
    """The same token in many lines is one token. -> [[name, first, last, x, y, closest to the spot, reached]]"""
    live, done = [], []
    for r in g:
        if r['k'] == 's':
            done += [q for q in live if r['t'] - q[2] > 2]; live = [q for q in live if r['t'] - q[2] <= 2]; used = set()
            for n, c, x, y, _ in r['o']:
                if n in NOT or c < 40: continue
                near = [(math.hypot(q[3] - x, q[4] - y), i) for i, q in enumerate(live) if q[0] == n and i not in used]
                if near and min(near)[0] < 1.3: i = min(near)[1]; used.add(i); q = live[i]; q[2:6] = r['t'], x, y, min(q[5], math.hypot(x, y)); q[7] += 1
                else: used.add(len(live)); live.append([n, r['t'], r['t'], x, y, math.hypot(x, y), 0, 1])
        elif r['k'] == 'p':
            near = [(math.hypot(q[3] - r['x'], q[4] - r['y']), i) for i, q in enumerate(live) if q[0] == r['n'] and not q[6]]
            if near and min(near)[0] < 1.6: live[min(near)[1]][6] = 1
            elif r['n'] not in NOT: live.append([r['n'], r['t'], r['t'], r['x'], r['y'], math.hypot(r['x'], r['y']), 1, 2])
    return [q for q in done + live if q[7] > 1 or q[6]]                                      # seen in only one line and not reached: it can be a mistake of the AI


def measure(g):
    s = [r for r in g if r['k'] == 's']; dur = s[-1]['t'] - s[0]['t']; T = B = U = far = idle = 0; grid = {}
    for a, b in zip(s, s[1:]):
        d = min(b['t'] - a['t'], 1.5); T += d; q = (round(a['x'] * 2), round(a['y'] * 2)); grid[q] = grid.get(q, 0) + d
        if a['b']: B += d; U += d * (a['b'][3] <= UNDER)
        far += d * (math.hypot(a['x'], a['y']) > a['z'] + .5); idle += d * (not a['g'] and math.hypot(b['x'] - a['x'], b['y'] - a['y']) < .2)
    tr = [q for q in tracks(g) if q[5] <= s[0]['z'] + .5]; names = {}
    for q in tr: n = names.setdefault(q[0], [0, 0]); n[0] += 1; n[1] += q[6]
    sky = [r['b'] for r in s if r['b']]; ms = sorted(r['ms'] for r in s); lost = sorted(r['u'] for r in s if r['u'] is not None); mid = lambda v: v[len(v) // 2] if v else None
    return dict(t=s[0]['t'], dur=dur, T=T, sky=B / T, under=U / B if B else None, far=far / T, idle=idle / T, names=names, picks=sum(r['k'] == 'p' for r in g), ms=mid(ms), slow=ms[int(len(ms) * .95)], looks=mid(sorted(1 / max(.001, b['t'] - a['t']) for a, b in zip(s, s[1:]))),
                lost=mid(lost), grid=grid, zone=s[0]['z'], center=[mid(sorted(q[i] for q in sky)) for i in (1, 2)] if sky else None, photos=[r['f'] for r in g if r['k'] == 'i'])


pc = lambda v: '-' if v is None else f'{v * 100:.0f}%'
part = lambda a, b: f'{b} of {a}' + (f' ({b * 100 / a:.0f}%)' if a else '')
def both(names, pick): v = [q for n, q in names.items() if pick(n)]; return sum(q[0] for q in v), sum(q[1] for q in v)


def draw(m):
    top = max(m['grid'].values()); z = m['zone']; R = max(6, z + 2)
    dots = ''.join(f'<rect x="{x / 2 - .25:.2f}" y="{-y / 2 - .25:.2f}" width=".5" height=".5" fill="#338ced" opacity="{.15 + .85 * math.sqrt(v / top):.2f}"/>' for (x, y), v in m['grid'].items() if abs(x) < R * 2 and abs(y) < R * 2)
    c = m['center']; sky = f'<circle cx="{max(-R, min(R, c[0]))}" cy="{max(-R, min(R, -c[1]))}" r=".7" fill="none" stroke="#fabf16" stroke-width=".22"/>' if c else ''
    return f'<svg viewBox="{-R} {-R} {2 * R} {2 * R}" role="img" aria-label="Where it was"><circle r="{z}" fill="none" stroke="#8d95a8" stroke-width=".07" stroke-dasharray=".3 .3"/>{dots}<path d="M-.35 0h.7M0-.35v.7" stroke="#fff" stroke-width=".14"/>{sky}</svg>'


def page(days):
    body = ''
    for day, found, bad in days:
        when = fields(day); body += f'<h2>{day}</h2>' + (f'<p>{bad} damaged lines were skipped.</p>' if bad else '')
        for m in reversed(found):
            f = [n for t, n in when if t <= m['t'] + 20 and m['t'] - t < 1800]; bubbles = both(m['names'], lambda n: 'Bubble' in n); good = both(m['names'], lambda n: n in GOOD and 'Bubble' not in n); rest = both(m['names'], lambda n: n not in GOOD and 'Bubble' not in n)
            rows = [('Under a balloon', pc(m['under']), 'of the time that it saw balloons'), ('It saw balloons', pc(m['sky']), 'of the time'), ('Bubbles reached', part(*bubbles), ''), ('Good tokens reached', part(*good), 'Token Link, Inspire, boosts...'), ('Other tokens reached', part(*rest), ''),
                    ('Standing with nothing to pick', pc(m['idle']), 'of the time'), ('Outside its zone', pc(m['far']), f"more than {m['zone']:g} tiles from its spot"), ('Time to look', f"{m['ms']:.0f} ms", f"slowest: {m['slow']:.0f} ms. Under 50 is good")] + ([('Last sure of its place', f"{m['lost']:.0f} s ago", 'by the edges of the field')] if m['lost'] is not None else [])
            tok = ''.join(f'<tr><td>{html.escape(n)}</td><td>{a}</td><td>{b}</td></tr>' for n, (a, b) in sorted(m['names'].items(), key=lambda q: -q[1][0])); shots = m['photos'][::max(1, math.ceil(len(m['photos']) / 8))]
            body += f'''<section><h3>{time.strftime('%H:%M', time.localtime(m['t']))} {html.escape(f[-1] if f else 'Unknown field')} <small>{int(m['dur'] // 60)}m {int(m['dur'] % 60):02d}s</small></h3><div class="g"><table>{''.join(f'<tr><td>{a}<small>{c}</small></td><td><b>{b}</b></td></tr>' for a, b, c in rows)}</table>
<div>{draw(m)}<small>Where it was, as the camera sees it. Cross: its spot. Dashed: its zone. Yellow: the middle of the balloons.</small></div><details open><summary>Tokens near its spot</summary><table><tr><th>Token</th><th>Seen</th><th>Reached</th></tr>{tok}</table></details></div>
<div class="p">{''.join(f'<a href="{html.escape(p)}"><img loading="lazy" src="{html.escape(p)}" alt="{html.escape(p[11:19])}"></a>' for p in shots if os.path.exists(os.path.join(STATS, 'gather', p)))}</div></section>'''
    return f'''<!DOCTYPE html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>AI Gather report</title><style>body{{margin:0 auto;max-width:1100px;padding:20px;background:#141824;color:#fff;font:16px/22px system-ui,sans-serif}}h1{{font-size:24px;margin:0}}h2{{font-size:18px;margin:24px 0 8px}}h3{{margin:0 0 10px;font-size:18px}}small,p{{color:#b9c0d0;font-weight:400}}td small{{display:block;font-size:13px;line-height:17px}}section{{background:#1f2535;border-radius:12px;padding:16px;margin-bottom:14px}}.g{{display:grid;grid-template-columns:repeat(auto-fit,minmax(270px,1fr));gap:20px;align-items:start}}table{{width:100%;border-collapse:collapse}}td,th{{padding:5px 0;border-bottom:1px solid #343c50;text-align:left;font-variant-numeric:tabular-nums}}td+td,th+th{{text-align:right;padding-left:10px}}svg{{display:block;width:100%;background:#141824;border-radius:8px;margin-bottom:8px}}.p{{display:grid;grid-template-columns:repeat(auto-fill,minmax(180px,1fr));gap:8px;margin-top:14px}}img{{width:100%;border-radius:6px;display:block}}summary{{cursor:pointer;margin-bottom:6px}}</style>
<h1>AI Gather report</h1><p>What the AI saw and where it thinks it walked. "Reached" means it walked to that place, not that the game gave the token. The balloons are found by their color, so compare with the photos.<br>The photos can show the chat of the game. Do not share this folder.</p>{body or '<p>There is nothing yet. Play with AI Gather for one full gather.</p>'}</html>'''


def main():
    folder = os.path.join(STATS, 'gather'); os.makedirs(folder, exist_ok=True); days = []
    for p in sorted(glob.glob(os.path.join(folder, '????-??-??.jsonl')))[-3:][::-1]:
        rows, bad = [], 0
        for line in open(p, encoding='utf-8', errors='replace'):
            try: r = json.loads(line); r['t'], r['k']; rows.append(r)
            except (ValueError, KeyError, TypeError): bad += 1
        days.append((os.path.basename(p)[:10], [measure(g) for g in gathers(rows)], bad))
    out = os.path.join(folder, 'report.html'); open(out, 'w', encoding='utf-8').write(page(days)); print(out)
    if '--quiet' not in sys.argv: os.startfile(out)


if __name__ == '__main__': main()
