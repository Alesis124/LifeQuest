"""Repair isolated clock/action pairs in spoken Spanish. All spans refer to the unmodified input."""

from __future__ import annotations

import re
from copy import deepcopy
from dataclasses import dataclass

from discourse_dev import add_e, record, overlaps, infinitive
from scoped import fold_offsets
from guards20 import REPORT
from conversation26 import groups, title

# Read a clock as a unit. The day part and any subsequent correction belong
# to this mention, never to a different action in the next clause.
HOURS = {
    key: i
    for i, key in enumerate(
        "cero una dos tres cuatro cinco seis siete ocho nueve diez once doce trece catorce quince dieciseis diecisiete dieciocho diecinueve veinte veintiuna veintidos veintitres".split()
    )
}
HOURS["uno"] = 1
CUE = r"(?:a las?|sobre las?|para las?|las?|tipo)"
FIX = r"(?:perdon(?:a)?|rectifico|quise decir|queria decir|digo|mejor|corrijo|en realidad)"
DAYPART = r"(?:de la (?:manana|tarde|noche|madrugada)|del mediodia)"
CLOCK = re.compile(
    r"(?<![\w:])(?:(?P<cue>" + CUE + r")\s+)?(?P<h>[01]?\d|2[0-3]|" + "|".join(HOURS) + r")"
    r"(?::(?P<m>[0-5]\d)|\s+y\s+(?P<plus>cuarto|media)|\s+menos\s+(?P<minus>cuarto))?"
    r"(?![\w:])(?:\s*h\b)?(?:\s+(?P<part>" + DAYPART + r"))?"
)
CORRECTION = re.compile(
    r"[\s,;.!]*(?:(?:no|espera)[, ]+)?"
    + FIX
    + r"[\s,;]*(?:(?:queria decir|quise decir|digo)[\s,;]+)?"
)
PERIOD = re.compile(r"\b(por la (?:manana|tarde|noche)|a mediodia|de madrugada)[, ]*$")
REPAIR = re.compile(r"\b" + FIX + r"\b")
# Unscheduled, quoted and negative clauses stay in the regular uncertainty pipeline.
GUARD = re.compile(
    r"\b(?:no|ni|nunca|tampoco|sin|si|cuando|salvo|hasta|excepto|evita|olvida|excluye|"
    r"igual|a lo mejor|quiza[s]?|tal vez|podria|puede que|segun|depende|dudo|en caso|a menos que|"
    r"antes de|despues de|a partir de|o|entre|ayer|anoche|ya (?:lo|la|me|las|he)|me dijeron|"
    r"borra|quita|elimina|descarta|cancela|confirma|mueve|cambia|textual|ejemplo|dijo|dice)\b"
)
ROUTINE = re.compile(
    r"\b(?:suelo|normalmente|habitualmente|rutina|cada|diariamente|a diario|todos? los|todas las|los lunes|lunes|martes|miercoles|jueves|viernes|sabado[s]?|domingo[s]?|durante|minutos?|horas?)\b"
)
COMMAND = r"(?:ponme|recuerdame|apuntame|anotame|programame|anota|apunta|agrega|anade)"
MED = r"(?:(?:el |un )?recordatorio (?:de |para )?)?(?:(?:tomar(?:me)?|tomarme) )?(?:(?:las?|mis?|una|unas) )?(?:pastillas?|medicacion|medicamentos?)"
FILLER = r"(?:(?:la |el )?lo que es |(?:la |el )?eso de )?"
FOOD = r"(?:(?:el|la) )?(?:comida|almuerzo|cena|desayuno)"
ACTIONS = re.compile(
    r"\b(?:(?P<med>" + COMMAND + r" (?:lo de )?" + MED + r")"
    r"|(?P<meal>(?:preparar|prepara|prepare|preparo|cocinar|cocina|cocine|cocino) "
    + FILLER
    + FOOD
    + r")"
    r"|(?P<table>(?:(?:poner|pon|ponga|pongo|preparar|prepara|prepare|preparo) "
    + FILLER
    + r"|(?<=y ))(?:la )?mesa(?: (?:de|para) "
    + FOOD
    + r")?)"
    r"|(?P<wash>me ducho|ducharme|me bano|banarme)"
    r"|(?P<simple>estudiar|entrenar|correr|leer|hacer ejercicio|ir al gimnasio|sacar (?:a mi|al) perro|regar las plantas)"
    r"|(?P<call>llamar a (?:mi )?[a-z]+))\b"
)
# Only permit fillers between the clock and the activity. A punctuation
# boundary blocks attachment except inside an explicit clock correction.
PRE = re.compile(
    r"[ ,]*(?:(?:eh|vale|pues|yo|por favor|tambien|me toca|quiero|que|debo|debere|tengo que|tendre que|necesito|voy a|"
    + COMMAND
    + r"|se me (?:ha|habia) olvidado|otra vez)[ ,]+)*"
)
POST = re.compile(r"[ ,]*(?:(?:por favor|otra vez|mejor|mas o menos|para)[ ,]+)*")
INTRO = re.compile(
    r"\b(?:" + COMMAND + r"|tengo que|tendre que|debo|necesito|quiero|me toca|voy a)\b"
)
GROUP_KEYS = ("tasks", "habits", "pending")
STATUS = {"tasks": "draft", "habits": "habit", "pending": "pending"}


@dataclass
class Clock:
    start: int
    end: int
    source: int
    hour: int
    minute: int
    part: str
    marked: bool
    revised: bool = False

    def value(self, lunch=False):
        hour = self.hour
        if hour < 12 and hour and ("tarde" in self.part or "noche" in self.part):
            hour += 12
        elif hour == 12 and ("noche" in self.part or "madrugada" in self.part):
            hour = 0
        elif lunch and not self.part and not self.marked and 1 <= hour <= 4:
            hour += 12
        return f"{hour:02}:{self.minute:02}"


def clocks(n):
    hits = []
    for m in CLOCK.finditer(n):
        prev = hits[-1] if hits else None
        revised = bool(prev and CORRECTION.fullmatch(n[prev.end : m.start()]))
        if not (m["cue"] or m["m"] or revised):
            continue
        if re.match(
            r"\s*(?:veces|personas|euros|paginas|kilos|mg|ml|pastillas?|minutos?)\b", n[m.end() :]
        ):
            continue
        hour = int(m["h"]) if m["h"].isdigit() else HOURS[m["h"]]
        minute = int(m["m"] or (15 if m["plus"] == "cuarto" else 30 if m["plus"] else 0))
        if m["minus"]:
            hour, minute = (hour - 1) % 24, 45
        pm = PERIOD.search(n[max(0, m.start() - 32) : m.start()])
        part = m["part"] or (pm[1] if pm else "")
        first = m.start()
        if revised:
            first, part = prev.start, part or prev.part
            hits.pop()
        hits.append(
            Clock(first, m.end(), m.start(), hour, minute, part, m["h"].startswith("0"), revised)
        )
    return hits


def action_title(text, m):
    if m.re is EXTRA:
        return text[m.start() : m.end()]
    if m["med"]:
        # Extract on the already normalized match, then restore the original
        # spelling. No strength, dose or recurrence is inferred.
        noun = re.search(
            r"(?:las?|mis?|una|unas)?\s*(?:pastillas?|medicacion|medicamentos?)$",
            m[0],
        )
        return "recordatorio de " + text[m.start() + noun.start() : m.end()].strip().lower()
    if m["table"]:
        return "poner la mesa" if not m[0].startswith("prepar") else "preparar la mesa"
    if m["meal"]:
        obj = re.search(FOOD + r"$", m[0])[0]
        return ("cocinar " if m[0].startswith("cocin") else "preparar ") + obj
    if m["wash"]:
        return "bañarme" if "ban" in m[0] else "ducharme"
    return text[m.start() : m.end()]


# Also accept bounded infinitives after an explicit planning verb, e.g.
# "a las nueve, perdón a las diez recuérdame renovar el pasaporte".
EXTRA = re.compile(
    r"\b(?P<other>[a-z]{2,}(?:ar|er|ir)(?:me|lo|la)?(?:\s+(?!(?:a las?|sobre|de la (?:tarde|manana|noche)|para las?|y|luego|o|cuando|que|por la|despues|perdon|hoy|manana)\b)[a-z]+){0,6})\b"
)
SENTENCE = re.compile(
    r"[.;!\n]+(?![ ,]*(?:" + FIX + r")\b)|\by (?=no me (?:apuntes|anotes|recuerdes|pongas))"
)
DATE = re.compile(r"\b(?:pasado manana|hoy|manana)\b")


def anchors(n):
    out = list(ACTIONS.finditer(n))
    for trigger in INTRO.finditer(n):
        pos = trigger.end()
        if n[pos : pos + 1] != " ":
            continue
        hit = EXTRA.match(n, pos + 1)
        if not hit or not infinitive(hit[0]) or len(hit[0]) > 66:
            continue
        if any(m.start() < hit.end() and m.end() > hit.start() for m in out):
            continue
        if re.search(
            r"\b(?:borrar|eliminar|quitar|cancelar|modificar|cambiar|posponer|deshacer|anular|confirmar|retirar|tomar|pastillas?|dosis|medicacion)\b",
            hit[0],
        ):
            continue
        out.append(hit)
    return sorted(out, key=lambda x: x.start())


def is_kind(m, kind):
    return m.re is ACTIONS and m[kind] is not None


def spoken(text, n, p):
    if not REPAIR.search(n) and not re.search(
        r"\b(?:ponme|ponga|apuntame|anotame|recuerdame|prepara|tendre que|me ducho|me bano)\b", n
    ):
        return
    if (
        re.search(r'[¿?«»"“”#]', text)
        or REPORT.search(n)
        or re.search(
            r"\b(?:suelo|normalmente|habitualmente|rutina|a diario|todos los dias|todas las mananas)\b",
            n,
        )
        or p.get("modifications")
    ):
        return
    hits = clocks(n)
    actions = anchors(n)
    if not hits or not actions or len(hits) > 35 or len(actions) > 24:
        return
    # A standalone existing habit is not a new order. Strong directives or
    # a local correction are required before repairing spoken schedules.
    if not (
        any(c.revised for c in hits)
        or any(is_kind(m, "med") for m in actions)
        or len(actions) >= 2
        and len(hits) >= 2
        and (INTRO.search(n) or any(is_kind(m, "table") for m in actions))
    ):
        return
    owned = [[] for _ in actions]
    for c in hits:
        options = []
        for i, m in enumerate(actions):
            if 0 <= m.start() - c.end <= 86:
                gap = n[c.end : m.start()]
                if PRE.fullmatch(gap):
                    options.append((len(gap) + (10 if "," in gap else 0), i))
            if 0 <= c.start - m.end() <= 38:
                gap = n[m.end() : c.start]
                if POST.fullmatch(gap):
                    options.append((len(gap) + (12 if "," in gap else 0), i))
        if options:
            best = sorted(options)
            if len(best) == 1 or best[0][0] != best[1][0]:
                owned[best[0][1]].append(c)
    # A deadline adjacent to the start clock must not be silently lost.
    for i, times in enumerate(owned):
        if len(times) != 1 or not is_kind(actions[i], "meal"):
            continue
        next_index = hits.index(times[0]) + 1
        if next_index < len(hits):
            other = hits[next_index]
            if (
                n[other.source : other.end].startswith("para las")
                and not n[times[0].end : other.start].strip(" ,")
                and not any(other in q for q in owned)
            ):
                times.append(other)
    boundaries = list(SENTENCE.finditer(n))
    # A self-correction such as '8:30, no, perdón 8:15' is local to the two
    # times. Preserve all negations outside their span.
    guarded = list(n)
    for clock in hits:
        if clock.revised:
            guarded[clock.start : clock.source] = " " * (clock.source - clock.start)
    guarded = "".join(guarded)
    used = []
    for i, (m, times) in enumerate(zip(actions, owned)):
        if not 1 <= len(times) <= 2:
            continue
        # Reject incomplete object spans, speech about other people, and
        # actions already carrying exclusions, references or specific dates.
        tail = n[m.end() :]
        if not re.match(
            r"(?:$|\s*$|[\s,.;!]+(?:$|[.,;!]|a las?\b|sobre\b|para las?\b|que\b|y\b|luego\b|despues\b|por favor\b|ademas\b|tambien\b|eh\b|vale\b|hoy\b|manana\b|\d+:))",
            tail,
        ) and not re.match(r"[,.;!]", tail):
            continue
        a, b = m.span()
        start = min(a, times[0].start)
        stop = max(b, times[-1].end)
        lo = max([0] + [v.end() for v in boundaries if v.end() <= start])
        hi = min([len(n)] + [v.start() for v in boundaries if v.start() >= stop])
        if (
            GUARD.search(guarded[lo:hi])
            or ROUTINE.search(n[lo:hi])
            or any(overlaps(a, b, x) for x in p.get("excluded", []) if x.get("source"))
        ):
            continue
        if m[0] in ("la mesa", "mesa") and not (
            i and is_kind(actions[i - 1], "meal") and a - actions[i - 1].end() < 65
        ):
            continue
        left = re.split(r"[.;!\n]|\b(?:luego|despues)\b", n[max(0, start - 96) : start])[-1]
        if re.search(
            r"\b(?:ella|el|ellos|ellas|mi (?:hermano|hermana|padre|madre|amigo|amiga)|le toca|[a-z]+ (?:tiene que|debe|va a))\b",
            left,
        ):
            continue
        if not (
            is_kind(m, "med")
            or m[0].startswith("me ")
            or INTRO.search(n[max(lo, start - 54) : a])
            or (is_kind(m, "meal") or is_kind(m, "table"))
            and len(actions) > 1
            or re.match(r"(?:ponga|pon |prepara |prepare |cocina )", m[0])
            or any(c.revised for c in times)
        ):
            continue
        current = [
            (k, q)
            for k in (*GROUP_KEYS, "preferences")
            for q in p.get(k, [])
            if q.get("source") and overlaps(a, b, q)
        ]
        if any(
            k in ("preferences", "pending")
            or q.get("condition")
            or q.get("alternatives")
            or q.get("sequence_duration")
            or q.get("activity_link")
            or q.get("reference")
            or set(q["fields"]) - {"time", "period", "date"}
            or q["source"][0] < a - 14
            or q["source"][1] > b + 18
            for k, q in current
        ):
            continue
        # One explicit date within this clause. 'Por la mañana' is a day part.
        dates = [
            dm
            for dm in DATE.finditer(n, lo, hi)
            if not re.search(r"\b(?:por|de) la\s*$", n[max(lo, dm.start() - 12) : dm.start()])
        ]
        if len(dates) > 1:
            continue
        if (
            dates
            and any(j != i and lo <= other.start() < hi for j, other in enumerate(actions))
            and not all(dm.end() <= actions[0].start() for dm in dates)
        ):
            continue
        lunch = bool(
            (is_kind(m, "meal") or is_kind(m, "table"))
            and re.search(r"\b(?:comida|almuerzo)\b", m[0])
        )
        if is_kind(m, "table") and not re.search(r"\b(?:cena|desayuno)\b", m[0]) and i:
            lunch |= bool(
                is_kind(actions[i - 1], "meal")
                and re.search(r"\b(?:comida|almuerzo)\b", actions[i - 1][0])
                and a - actions[i - 1].end() < 85
            )
        if any(
            (c.hour > 12 and ("manana" in c.part or "madrugada" in c.part))
            or (c.hour < 6 and "noche" in c.part)
            for c in times
        ):
            continue
        values = list(dict.fromkeys(c.value(lunch) for c in times))
        guess = any(c.value() != c.value(lunch) for c in times)
        if len(values) > 1 and not (is_kind(m, "meal") or is_kind(m, "table")):
            continue
        uncertain = guess or len(values) > 1
        r = record(text, a, b, "possible" if uncertain else "firm", source_rule="spoken_clock")
        r["title"] = action_title(text, m)
        if dates:
            dm = dates[0]
            r["fields"]["date"] = [text[dm.start() : dm.end()]]
            add_e(r, text, dm.start(), dm.end(), "date")
        elif any(q["fields"].get("date") for k, q in current):
            continue
        if uncertain:
            r["schedule_unresolved"] = True
            r["clock_choices"] = values
            if len(values) == 1:
                r["suggested_time"] = values[0]
            else:
                r["tentative_schedule"] = {"time": values}
        else:
            r["fields"]["time"] = values
        for c in times:
            add_e(r, text, c.source, c.end, "time_candidate" if uncertain else "time")
            if c.revised:
                add_e(r, text, c.start, c.source, "superseded_clock")
            used.append((c.start, c.end))
            # 'Quería decir' can look like an infinitive task to the first pass.
            if c.revised:
                for key in GROUP_KEYS:
                    p[key] = [
                        q
                        for q in p[key]
                        if not (
                            q.get("source")
                            and c.start <= q["source"][0] < q["source"][1] <= c.source
                            and fold_offsets(q["title"]) in ("decir", "queria decir", "quise decir")
                        )
                    ]
        for k, q in current:
            p[k].remove(q)
        p["pending" if uncertain else "tasks"].append(r)
        if is_kind(m, "med"):
            for q in list(p["pending"]):
                if (
                    q.get("state") == "reference"
                    and q.get("source")
                    and start <= q["source"][0] < a
                ):
                    p["pending"].remove(q)
                    p["review"] = [
                        v
                        for v in p.get("review", [])
                        if v != "Referencia pendiente de resolver: " + q["title"]
                    ]
        if "review_candidates" in p:
            p["review_candidates"] = [
                q for q in p["review_candidates"] if not q.get("source") or not overlaps(a, b, q)
            ]
    if not used:
        return
    for k in GROUP_KEYS:
        p[k].sort(key=lambda q: q.get("source", [len(text)])[0])
    if len(p["tasks"]) > 1 and all(
        q.get("source_rule") == "spoken_clock" and set(q["fields"]) == {"time"} for q in p["tasks"]
    ):
        p["tasks"].sort(key=lambda q: q["fields"]["time"][0])
    # Keep unmatched occurrences elsewhere in the dictation.
    if "unassigned" in p:
        available = list(used)
        remaining = []
        for item in p["unassigned"]:
            in_pair = next(((a, b) for a, b in available if item in text[a:b]), None)
            if in_pair is None:
                remaining.append(item)
            else:
                available.remove(in_pair)
        p["unassigned"] = remaining


def combine(text, k, seq):
    """One dialogue ID per group already rendered on one line by the chat."""
    if len(seq) < 2:
        return seq
    copies = [
        dict(row, id=i, origin_turn=0, last_turn=0, status=STATUS[k]) for i, row in enumerate(seq)
    ]
    result = []
    for group in groups(copies):
        members = [seq[q["id"]] for q in group]
        r = members[0]
        link = r.get("activity_link", {}).get("kind")
        duration = r.get("sequence_duration")
        if len(members) != 2 or not (
            link in ("communication_method", "shared_condition") or duration
        ):
            result.extend(members)
            continue
        other = members[1]
        if not all(q.get("source") for q in members) or any(
            q.get("completed_occurrence") for q in members
        ):
            result.extend(members)
            continue
        left, right = r["source"][0], other["source"][1]
        if left >= right or right - left > 340:
            result.extend(members)
            continue
        if link == "communication_method":
            r["title"] = r["title"] + " (llamar o aplazar la conversación)"
            r["method_options"] = deepcopy(other.get("alternatives", []))
        else:
            r["title"] = r["title"] + " y " + title(other)[:1].lower() + title(other)[1:]
        r["fields"] = {**other["fields"], **r["fields"]}
        r["evidence"].extend(e for e in other.get("evidence", []) if e not in r["evidence"])
        r["linked_sources"] = [q["source"] for q in members]
        r["source"] = [left, right]
        r["text"] = text[left:right]
        if duration:
            r["fields"]["duration"] = list(duration["duration_min"])
        result.append(r)
    return result


# In "respondo correos o termino antes si ...", the condition governs the
# alternative, not the original activity. Preserve its own source span.
EXIT = re.compile(
    r"\s*,?\s+o\s+(?:igual |quizas? |a lo mejor )?(?:corto|termino|acabo|cortar|terminar|acabar|salgo|me voy) antes (?P<condition>si [^.,;!?\n]{3,88})(?=$|[,.;!?\n])"
)


def retain_exit(text, n, p):
    for row in p.get("pending", []):
        if not row.get("source") or row.get("alternatives") or row.get("alternative_exit"):
            continue
        match = EXIT.match(n, row["source"][1])
        if not match or re.search(
            r"\b(?:pero|aunque|luego|y tengo|tambien|despues)\b", match["condition"]
        ):
            continue
        start, stop = match.span("condition")
        if any(
            q.get("source") and overlaps(match.start(), stop, q)
            for k in (*GROUP_KEYS, "excluded")
            for q in p.get(k, [])
            if q is not row
        ):
            continue
        row["alternative_exit"] = {"condition": text[start:stop], "source": [start, stop]}
        add_e(row, text, start, stop, "alternative_exit")


def refine(text, proposal):
    if not text or len(text) > 16000:
        return proposal
    p = deepcopy(proposal)
    n = fold_offsets(text)
    spoken(text, n, p)
    retain_exit(text, n, p)
    for k in GROUP_KEYS:
        p[k] = combine(text, k, p.get(k, []))
    return p
