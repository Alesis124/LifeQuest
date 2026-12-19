"""Normalise Spanish phrases while preserving evidence in the original dictation."""

import re
from contextvars import ContextVar
from assistant39 import Assistant39
from dialogue8 import RISK
from language40 import lookup, definition, nearest, search, PHRASES, key, valid_alias
from scoped import fold_offsets
from text_features import tokens, norm

runtime = ContextVar("assistant40", default={})
GROUPS = ("tasks", "habits", "pending", "preferences", "excluded", "modifications")
HOURS = {
    w: i + 1
    for i, w in enumerate(
        "una dos tres cuatro cinco seis siete ocho nueve diez once doce".split()
    )
}
MIN = {
    "cinco": 5,
    "diez": 10,
    "cuarto": 15,
    "veinte": 20,
    "veinticinco": 25,
    "media": 30,
    "treinta": 30,
    "cuarenta": 40,
    "cuarenta y cinco": 45,
    "cincuenta": 50,
}
CLOCK = re.compile(
    r"\b(?:a|sobre|para|desde|hasta|de) (?:la|las) (?P<h>"
    + "|".join(HOURS)
    + r"|1[0-2]|[1-9])(?: (?P<link>y|menos) (?P<m>"
    + "|".join(sorted(MIN, key=len, reverse=True))
    + r"))?(?: (?:de|por) la (?P<p>manana|tarde|noche|madrugada))?\b"
)
ALIASES = {key(a): b for a, b in PHRASES.items() if a != b}


def edits(text, aliases):
    n = fold_offsets(text)
    # Spoken corrections with a self-interruption, separated from the verb
    # by dictation punctuation. Keep the final clock only.
    retraction = r"\ba las?\s+(?:[01]?\d|2[0-3]):[0-5]\d[, .…-]+(?:perdon(?:a|e)?[, .…-]+)?(?:queria decir|quise decir|me referia a|rectifico|corrijo)[, .…-]+(?=a las?\s+(?:[01]?\d|2[0-3]):[0-5]\d\b)"
    for m in re.finditer(retraction, n):
        clock = re.match(r"a las?\s+(?:[01]?\d|2[0-3]):[0-5]\d\b", n[m.end() :])
        if clock:
            yield m.start(), m.end(), " "
            stop = m.end() + clock.end()
            if re.match(r"\.\s+(?:[a-z]+(?:ar|er|ir)(?:me|lo|la|se)?|ir)\b", n[stop:]):
                yield stop, stop + 1, ","
    # Courtesy addressed to the assistant is not a prerequisite for the errand.
    for m in re.finditer(
        r"\bsi (?:eres|es|fuera|fuese|fueras) (?:tan )?amable[, ]+(?=(?:anot|apunt|recuerd|agend|registr|ponme|pongame))",
        n,
    ):
        yield m.start(), m.end(), "por favor, "
    for m in CLOCK.finditer(n):
        if not m["p"] or text[m.end() :].startswith(":"):
            continue
        h = HOURS[m["h"]] if m["h"] in HOURS else int(m["h"])
        minute = MIN.get(m["m"], 0)
        if m["link"] == "menos":
            h -= 1
            minute = 60 - minute
        if m["p"] in ("tarde", "noche"):
            if h < 12:
                h += 12
            elif h == 12 and m["p"] == "noche":
                h = 0
        elif m["p"] == "madrugada" and h == 12:
            h = 0
        end = m.end("m") if m["m"] else m.end("h")
        yield m.start("h"), end, f"{h:02}:{minute:02}"
    full = {**ALIASES, **{key(a): b for a, b in aliases.items() if valid_alias(a, b)}}
    for m in re.finditer(
        r"\b(?:"
        + "|".join(re.escape(x) for x in sorted(full, key=len, reverse=True))
        + r")\b",
        key(text),
    ):
        yield m.start(), m.end(), full[m[0]]
    for m in re.finditer(
        r"\b(?:tengo que estar|me toca estar|voy a estar|debo estar|tengo que seguir) (\w+(?:ando|iendo|yendo))\b",
        n,
    ):
        lemma = lookup(text[m.start(1) : m.end(1)], True)
        if lemma and lemma[1] == "verb":
            start = m.start() + m[0].rfind(" ", 0, m.start(1) - m.start() - 1) + 1
            if "voy a estar" in m[0]:
                start = m.start() + 6
            yield start, m.end(), lemma[0]


def normalize(text, aliases):
    out = []
    bounds = [0]
    last = 0
    for a, b, replacement in sorted(edits(text, aliases)):
        if a < last or b > len(text):
            continue
        out.append(text[last:a])
        bounds.extend(range(last + 1, a + 1))
        out.append(replacement)
        bounds.extend(
            a + round((b - a) * i / len(replacement))
            for i in range(1, len(replacement) + 1)
        )
        last = b
    out.append(text[last:])
    bounds.extend(range(last + 1, len(text) + 1))
    return "".join(out), bounds


def remap(obj, bounds, text, offset, seen=None):
    if seen is None:
        seen = set()
    if id(obj) in seen:
        return
    seen.add(id(obj))
    if isinstance(obj, dict):
        for k, v in obj.items():
            if (
                k
                in (
                    "source",
                    "clock_source",
                    "condition_source",
                    "referent_source",
                    "time_source",
                )
                and isinstance(v, list)
                and len(v) == 2
                and all(isinstance(z, int) and 0 <= z < len(bounds) for z in v)
            ):
                a, b = (bounds[z] + offset for z in v)
                obj[k] = [a, b]
                if k == "source" and "text" in obj:
                    obj["text"] = text[a:b]
            elif k in ("linked_sources", "members") and isinstance(v, list):
                obj[k] = [
                    [bounds[z] + offset for z in pair]
                    if isinstance(pair, list)
                    and len(pair) == 2
                    and all(isinstance(z, int) and 0 <= z < len(bounds) for z in pair)
                    else pair
                    for pair in v
                ]
            elif isinstance(v, (dict, list)):
                remap(v, bounds, text, offset, seen)
    elif isinstance(obj, list):
        for x in obj:
            remap(x, bounds, text, offset, seen)


def chunks(t):
    ts = tokens(t)
    i = start = 0
    while len(ts) - i > 512:
        end = i + 512
        for j in range(end - 1, i + 255, -1):
            if ts[j][0] in ".!?;" or "\n" in t[ts[j][2] : ts[j + 1][1]]:
                end = j + 1
                break
        cut = ts[end][1]
        yield start, t[start:cut]
        i, start = end, cut
    if start < len(t):
        yield start, t[start:]


def preserve_labels(text, plan, analyze, aliases):
    # A phrase can inform recognition/search while the visible title remains
    # what the speaker actually said. Explicit personal mappings take priority.
    folded = key(text)
    if not any(w in folded for w in ALIASES) or any(key(a) in folded for a in aliases):
        return
    original = analyze(text)
    for group in ("tasks", "habits", "pending"):
        for row in plan.get(group, []):
            if not row.get("source"):
                continue
            for other in original.get(group, []):
                if (
                    other.get("source") != row["source"]
                    or other["fields"] != row["fields"]
                    or other.get("condition") != row.get("condition")
                    or other.get("alternatives")
                ):
                    continue
                source = key(text[slice(*row["source"])])
                if key(other["title"]) != source or source == key(row["title"]):
                    continue
                if any(source.startswith(w) for w in ALIASES):
                    row["interpretation"] = row["title"]
                    row["title"] = other["title"]
                break


def analyze_message(text, analyze):
    result = None
    for offset, part in chunks(text):
        cleaned, bounds = normalize(part, runtime.get().get("aliases", {}))
        plan = analyze(cleaned)
        seen = set()
        for group in GROUPS:
            rows = plan.setdefault(group, [])
            for row in rows:
                cond = row.get("condition")
                if cond and row.get("fields", {}).get("time"):
                    # Keep a time attached to the task from being repeated inside
                    # the preceding condition. Do not remove independent deadlines.
                    for e in row.get("evidence", []):
                        if e.get("field") != "condition":
                            continue
                        m = re.fullmatch(r"(.+?)\s+a las? (\d{1,2}:\d\d)", cond, re.I)
                        if (
                            m
                            and m[2].zfill(5) in row["fields"]["time"]
                            and e["source"][1] <= row["source"][0]
                        ):
                            row["condition"] = m[1]
                            end = e["source"][0] + len(m[1])
                            row["condition_source"] = e["source"] = [
                                e["source"][0],
                                end,
                            ]
                remap(row, bounds, text, offset, seen)
            if result is not None:
                result[group].extend(rows)
        if not offset and len(text) == len(part) and cleaned != part:
            preserve_labels(part, plan, analyze, runtime.get().get("aliases", {}))
        if result is None:
            result = plan
        else:
            result["segmented"] = True
    return result or {g: [] for g in GROUPS}


class Assistant40(Assistant39):
    engine_version = 40

    def __init__(self, state, today, analyze):
        super().__init__(state, today, analyze)
        base = self.dialogue.analyze
        self.dialogue.analyze = lambda t: analyze_message(t, base)

    def _handle11(self, text, n):
        cfg = runtime.get()
        if not re.search(RISK, n):
            q = re.fullmatch(
                r'\s*¿?(?:qu[eé] significa|define|significado de|qu[eé] quiere decir)\s+[«“"]?([\wáéíóúüñ -]{1,62})[»”"]?[.?!]?\s*',
                text,
                re.I,
            )
            if q:
                return self.out(
                    "dictionary", definition(q[1].strip(), cfg.get("aliases", {}))
                )
            q = re.fullmatch(
                r"¿?(?:busca|buscar|encuentra) en (?:mi|el) borrador (?:algo (?:sobre|de) )?(.{2,128}?)[?.]?",
                text.strip(),
                re.I,
            )
            if q:
                return self.out(
                    "find",
                    search(
                        cfg.get("semantic"),
                        q[1],
                        self.dialogue.active(
                            {"draft", "pending", "habit", "confirmed"}
                        ),
                    ),
                )
        return super()._handle11(text, n)
