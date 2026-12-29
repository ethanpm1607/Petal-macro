# AI Gather - vision: loads the model and returns the tokens it sees. License GPL-3.0.
import ast
import numpy as np
import cv2
import onnxruntime as ort


OLD = {'Duplicado': 'Duplicate', 'Otro': 'Other'}          # names in the first model


class Vision:
    def __init__(s, path='model.onnx', conf=.35, iou=.5):
        have = ort.get_available_providers()
        use = [p for p in ('DmlExecutionProvider', 'CUDAExecutionProvider', 'CPUExecutionProvider') if p in have]
        s.ses = ort.InferenceSession(path, providers=use)
        s.using = s.ses.get_providers()[0]
        i = s.ses.get_inputs()[0]
        s.inp, (s.H, s.W) = i.name, i.shape[2:]
        s.names = {k: OLD.get(n, n) for k, n in ast.literal_eval(s.ses.get_modelmeta().custom_metadata_map['names']).items()}
        s.conf, s.iou = conf, iou

    def see(s, bgr):
        """BGR image -> [(name, conf, x, y, w, h)] in image pixels (center and size)."""
        h, w = bgr.shape[:2]
        r = min(s.W / w, s.H / h); nw, nh = round(w * r), round(h * r)
        dx, dy = (s.W - nw) // 2, (s.H - nh) // 2
        img = np.full((s.H, s.W, 3), 114, np.uint8)
        img[dy:dy + nh, dx:dx + nw] = cv2.resize(bgr, (nw, nh), interpolation=cv2.INTER_LINEAR)
        t = img[:, :, ::-1].transpose(2, 0, 1)[None].astype(np.float32) / 255
        p = s.ses.run(None, {s.inp: t})[0][0].T
        cl = p[:, 4:].argmax(1); cf = p[:, 4:].max(1)
        # a duplicate ring and the token inside share the same place, so the ring is read apart
        dup = next((k for k, v in s.names.items() if v == 'Duplicate'), None)
        out = []
        groups = [(cl, cf)]
        if dup is not None:
            q = p[:, 4:].copy(); q[:, dup] = 0
            groups = [(q.argmax(1), q.max(1)), (np.full(len(p), dup), p[:, 4 + dup])]
        for c, f in groups:
            m = f > s.conf
            if not m.any(): continue
            b, c, f = p[m, :4], c[m], f[m]
            boxes = np.c_[b[:, :2] - b[:, 2:] / 2, b[:, 2:]]
            for k in np.array(cv2.dnn.NMSBoxes(boxes.tolist(), f.tolist(), s.conf, s.iou)).flatten():
                x, y, bw, bh = b[k]
                out.append((s.names[int(c[k])], float(f[k]), float((x - dx) / r), float((y - dy) / r), float(bw / r), float(bh / r)))
        return out
