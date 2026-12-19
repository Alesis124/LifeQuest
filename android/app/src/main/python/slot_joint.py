"""Time-to-activity pointer with the original joint encoder."""

import re, copy, numpy as np
from pathlib import Path
from neural import load, context, linear, soft, gelu
from discourse_dev import record, add_e
from text_features import tokens, norm

from pack_path import ROOT
CLOCK = re.compile(r"\b(?:[01]?\d|2[0-3]):[0-5]\d\b")


class Runtime:
    def __init__(self):
        self.enc = load(ROOT / "slot_joint_enc.npz")
        self.m = load(ROOT / "slot_joint.npz")

    def predict(self, t):
        ts = tokens(t)
        loc = {a: i for i, (_, a, b) in enumerate(ts)}
        clocks = list(CLOCK.finditer(t))
        n = len(ts)
        if (
            not clocks
            or n > 512
            or len(clocks) > 16
            or any(m.start() not in loc for m in clocks)
        ):
            return []
        h = context(self.enc, t)
        m = self.m
        out = []
        x = linear(m, h, "tok")
        for clock in clocks:
            i = loc[clock.start()]
            r = np.arange(n) - i
            d = np.clip(r / 20, -4, 4)
            f = np.stack([d, abs(d), r < 0, r == 0, abs(r) <= 5], 1).astype(np.float32)
            y = np.broadcast_to(linear(m, h[i], "clock"), x.shape)
            l = linear(
                m,
                gelu(linear(m, np.concatenate((x, y, x * y, f), 1), "scorer.0")),
                "scorer.3",
            )
            l[i] = -1e4

            def avg(v):
                return v.mean(0) if len(v) else np.zeros_like(h[i])

            pooled = np.concatenate(
                (h[i], avg(h[max(0, i - 8) : i]), avg(h[i + 1 : i + 9]))
            )
            pres = linear(m, gelu(linear(m, pooled, "presence.0")), "presence.2")[0]
            ps, pe = soft(l, 0).T
            a0 = np.arange(n)[:, None]
            b0 = a0 + np.arange(12)[None, :]
            scores = np.where(
                (b0 < n) & ((a0 < i) == (b0 < i)),
                ps[:, None] * pe[b0.clip(max=n - 1)],
                -1,
            )
            a, u = np.unravel_index(scores.argmax(), scores.shape)
            b = a + u
            out.append(
                dict(
                    source=[ts[a][1], ts[b][2]],
                    clock_source=[clock.start(), clock.end()],
                    time=clock.group().zfill(5),
                    presence=float(1 / (1 + np.exp(-pres))),
                    span_confidence=float(np.sqrt(scores[a, u])),
                )
            )
        return out

    def candidate(self, t, p, threshold=0.75, span=0.60, rows=None):
        clocks = list(CLOCK.finditer(t))
        n = norm(t)
        if not 2 <= len(clocks) <= 6 or not p["tasks"]:
            return p, False
        if re.search(
            r"\b(?:cada|todos los|a diario|mejor|rectifico|perdon|repite|otra vez|misma hora|hasta|desde|de la manana|de la tarde|de la noche|o a las|no a las|si me|depende|no se si|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|durante|minutos|horas|mediodia|pasado|hoy|ayer)\b",
            n,
        ):
            return p, False
        if any(
            set(q["fields"]) - {"time"}
            or q.get("reference")
            or q.get("referent_source")
            for q in p["tasks"]
        ):
            return p, False
        rows = self.predict(t) if rows is None else rows
        new = []
        for q in rows:
            if q["presence"] <= 1 - threshold:
                continue
            if q["presence"] < threshold or q["span_confidence"] < span:
                return p, False
            a, b = q["source"]
            x, y = q["clock_source"]
            title = t[a:b]
            if (
                not re.match(
                    r"^[a-záéíóúñü]+(?:ar|er|ir)(?:me|te|se|lo|la|los|las|nos)?\b",
                    title,
                    re.I,
                )
                or any(c in title for c in ",.;!?")
                or CLOCK.search(title)
            ):
                return p, False
            if any(
                a < r["source"][1] and r["source"][0] < b
                for r in p["pending"]
                + p["excluded"]
                + p["preferences"]
                + p["habits"]
                + p["modifications"]
            ):
                return p, False
            r = record(
                t,
                a,
                b,
                "firm",
                {"time": [q["time"]]},
                source_rule="learned_time_conditioned_pointer",
            )
            add_e(r, t, x, y, "time")
            new.append(r)
        if not new:
            return p, False
        if any(
            not any(
                a["source"][0] < b["source"][1] and b["source"][0] < a["source"][1]
                for b in new
            )
            for a in p["tasks"]
        ):
            return p, False
        if any(
            a["source"][0] < b["source"][1] and b["source"][0] < a["source"][1]
            for i, a in enumerate(new)
            for b in new[i + 1 :]
        ):
            return p, False
        out = copy.deepcopy(p)
        out["tasks"] = sorted(new, key=lambda x: x["source"])
        out["can_apply"] = False
        changed = [(q["title"], q["fields"]) for q in out["tasks"]] != [
            (q["title"], q["fields"]) for q in p["tasks"]
        ]
        return (out, True) if changed else (p, False)
