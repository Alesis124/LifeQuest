import copy, re, bisect, numpy as np
from neural import load, context, linear, soft, gelu
from text_features import tokens, norm
from pathlib import Path
from discourse_dev import add_e, remove_field

from pack_path import ROOT


def base_vectors(t, aa, ss, h):
    ts = tokens(t)
    starts = [x[1] for x in ts]
    ends = [x[2] for x in ts]
    w = h.shape[-1]

    def pool(a, b):
        i = min(len(ts) - 1, bisect.bisect_right(ends, a))
        j = max(i + 1, bisect.bisect_left(starts, b))
        return h[i:j].mean(0)

    av = [pool(a, b) for a, b, _ in aa]
    out = []
    for s, e, _ in ss:
        sv = pool(s, e)
        v = []
        for i, (a, b, _) in enumerate(aa):
            x, y = sorted((a, s))
            l = min(b, e)
            r = max(a, s)
            gap = t[l:r] if l < r else ""
            d = max(0, r - l)
            g = norm(gap)
            inter = sum(x < q[0] < y for q in aa)
            other = sum(x < q[0] < y for q in ss)
            f = [
                min(d, 300) / 100,
                float(e <= a),
                min(inter, 4) / 4,
                min(other, 4) / 4,
                float(bool(re.search(r"[.;!?]", gap))),
                float(bool(re.search(r"\b(?:y|luego|despues|ademas)\b", g))),
                float(
                    bool(re.search(r"\b(?:quiero|debo|tengo que|necesito|toca)\b", g))
                ),
                len(g.split()) / 30,
                0.0,
            ]
            v.append(
                np.concatenate([av[i], sv, np.abs(av[i] - sv), np.array(f, np.float32)])
            )
        v.append(
            np.concatenate(
                [
                    np.zeros(w, np.float32),
                    sv,
                    np.abs(sv),
                    np.array([0, 0, 0, 0, 0, 0, 0, 0, 1], np.float32),
                ]
            )
        )
        out.append(v)
    return np.asarray(out, np.float32)


def vectors(t, aa, ss, h):
    base = base_vectors(t, aa, ss, h)
    ts = tokens(t)
    starts = [x[1] for x in ts]
    ends = [x[2] for x in ts]
    w = h.shape[-1]

    def context(a, b):
        i = min(len(ts) - 1, bisect.bisect_right(ends, a))
        j = max(i + 1, bisect.bisect_left(starts, b))
        left = h[max(0, i - 5) : i]
        right = h[j : min(len(ts), j + 5)]
        return np.concatenate(
            [
                left.mean(0) if len(left) else np.zeros(w, np.float32),
                right.mean(0) if len(right) else np.zeros(w, np.float32),
            ]
        )

    out = []
    av = [context(a, b) for a, b, _ in aa]
    for s, e, _ in ss:
        sv = context(s, e)
        out.append(
            [np.concatenate([a, sv]) for a in av]
            + [np.concatenate([np.zeros(w * 2, np.float32), sv])]
        )
    return np.concatenate([base, np.asarray(out, np.float32)], axis=-1)


class Ownership:
    def __init__(self, version=2):
        self.enc = load(ROOT / "model4.pt")
        self.h = load(ROOT / "ownership_head_v2.pt")

    def candidate(self, t, p, threshold=0.9):
        # The head has been trained only on explicitly scheduled one-time activities.
        # Do not let it reinterpret recurrent tasks, corrections, relative times or intervals.
        out = copy.deepcopy(p)
        a = out["tasks"]
        s = [
            (m.start(), m.end(), 0)
            for m in re.finditer(r"\b(?:[01]?\d|2[0-3]):[0-5]\d\b", t)
        ]
        if not 2 <= len(a) <= 5 or not len(a) <= len(s) <= len(a) + 2:
            return out, False
        if re.search(
            r"\b(?:mejor|rectifico|perdon|repite|otra vez|misma hora|todos los dias|cada dia|hasta|desde|de la manana|de la tarde|de la noche|o a las|no a las|si me|depende|no se si|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b",
            norm(t),
        ):
            return out, False
        if any(
            set(q["fields"]) - {"time"}
            or q.get("reference")
            or q.get("referent_source")
            for q in a
        ):
            return out, False
        if any(q["source"][0] < 0 or q["source"][1] > len(t) for q in a):
            return out, False
        anchors = [(*q["source"], i) for i, q in enumerate(a)]
        if any(
            x[0] < y[1] and y[0] < x[1]
            for i, x in enumerate(anchors)
            for y in anchors[i + 1 :]
        ):
            return out, False
        if any(x[0] < y[1] and y[0] < x[1] for x in anchors for y in s):
            return out, False
        h = context(self.enc, t)
        v = vectors(t, anchors, s, h)
        for key in ["net.0", "net.3"]:
            v = gelu(linear(self.h, v, key))
        probs = soft(linear(self.h, v, "net.5").squeeze(-1))
        mapping = probs.argmax(-1)
        if min(probs.max(-1)) < threshold or any(
            sum(mapping == i) != 1 for i in range(len(a))
        ):
            return out, False
        for i, q in enumerate(a):
            j = list(mapping).index(i)
            x, y, _ = s[j]
            v = t[x:y]
            v = v.zfill(5)
            if q["fields"].get("time") == [v]:
                continue
            remove_field(q, "time")
            q["fields"]["time"] = [v]
            add_e(q, t, x, y, "time")
            q["source_rule_time"] = "learned_ownership_experimental"
        changed = any(q["fields"] != r["fields"] for q, r in zip(a, p["tasks"]))
        out["can_apply"] = False
        return out, changed
