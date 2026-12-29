# AI Gather - brain: joins each token with the ring of a duplicated one. What to walk to is decided in gather.py (Picker).
# Based on ideas from BSS AI (github.com/CuzImSlymi/bssai) and Natro Macro. License GPL-3.0.


def split_duplicates(boxes):
    """boxes: [(name, conf, x, y, w, h)] in pixels, center and size. 'Duplicate' = the ring.
    Returns [(name, conf, x, y, ring|None)]: ring is the box of the ring around the token."""
    rings = [c for c in boxes if c[0] == 'Duplicate']; out, used = [], set()
    for c in boxes:
        if c[0] == 'Duplicate': continue
        a = [(abs(c[2] - q[2]) + abs(c[3] - q[3]), i) for i, q in enumerate(rings)
             if abs(c[2] - q[2]) < q[4] * .3 and abs(c[3] - q[3]) < q[5] * .3 and c[5] <= q[5] * 1.15 and c[5] >= q[5] * .4]
        i = min(a)[1] if a else None
        if i is not None: used.add(i)
        out.append((*c[:4], rings[i] if i is not None else None))
    # ring with no known token inside: still worth it
    out += [('Other', q[1], q[2], q[3], q) for i, q in enumerate(rings) if i not in used]
    return out
