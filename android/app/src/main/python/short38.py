"""Small Spanish appointment phrases. Never pick an implicit AM/PM or guess a date."""

import re
from copy import deepcopy

from discourse_dev import add_e, record
from guards20 import REPORT
from scope37 import GUARD, clocks
from scoped import fold_offsets
from text_features import norm

DAY = r"(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)"
DATE = re.compile(r"\b(?:pasado manana|hoy|manana|(?:(?:el )?(?:proximo )?)" + DAY + r")\b")
REPEAT = re.compile(
    r"\b(?:a diario|todos los dias|cada dia|(?:cada |los |todos los )" + DAY + r"s?)\b"
)
PREFIX = re.compile(
    r"(?:(?:oye|vale|pues|por favor)[, ]+)*(?:(?:apunta(?:me)?|anota(?:me)?|anade(?:me)?|agrega(?:me)?|recuerdame|programa(?:me)?|ponme|tengo que|debo|hay que|quiero apuntar)\s+(?:lo de\s+)?)?"
)
# A time by itself, a question, a reported/negative/conditional statement or a
# conversation command must never turn into a title through this path.
BLOCK = re.compile(
    r"\b(?:son|eran|seran|hoy|ayer|manana|tarde|noche|madrugada|mediodia|hora|horas|veces|"
    r"todos|todas|diario|siempre|nunca|cada|normalmente|suelo|normal|entiendo|esto|eso|yo|tu|"
    r"me|se|te|hay|es|era|sera|esta|estas|estamos|estan|estoy|llega|viene|vas|voy|vamos|va|"
    r"que|porque|como|donde|cual|cuales|cuanto|cuantos|hace|dice|decia|dije|dijo|quiere|quiero|"
    r"puedo|puede|pues|tengo|tiene|debe|debo|he|has|ha|ya|puedes|necesito|debemos|"
    r"nada|todo|algo|bien|mal|vale|ok|gracias|hola|adios|perfecto|perdon|mejor|listo|"
    r"camb\w*|modific\w*|elimin\w*|borr\w*|cancel\w*|anul\w*|muev\w*|mover\w*|confir\w*|"
    r"deshaz\w*|recuper\w*|resum\w*|tarea|tareas|recordatorio|aviso|alarma|otra|otro|primera|"
    r"segunda|las|un|una|delante|despues|antes|favor|durante|minutos|vez|veces|pasado|"
    r"levant\w*|despiert\w*|despert\w*|descanso|naci|salio|llego|toca|termine|fue|"
    r"anade|agrega|apunta|anota|recu\w*me|pon|pasa|pasalo|deja|quita|quitar|ningun[oa]?|amb[oa]s|ningun[oa]s|mismo|exacto|informacion|ahora|casi|todavia|creo|pense|pienso|parece|siento|duele|sangro|saldra|tampoco|acaso|llueve|llovia|anoche|dia|hoy|hora|fecha|diario|igual|decir|"
    r"medic\w*|pastill\w*|dosis|insulina|inyecc\w*|jarabe|antibiotico|morir\w*|matar\w*|"
    r"hacerm\w*|dano|herir\w*|agredi\w*|arma\w*|viol\w*|veneno|sangr\w*|fatal|ayuda|"
    r"lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)\b"
)
LINK = re.compile(r"[.,;\n]|\by\b(?!\s+(?:media|cuarto)\b)")
# Multiword free-text labels can be arbitrary noun complements, not unbounded
# narrative text. These are structural checks independent of the subject.
LABEL = re.compile(r"[a-zñü][a-zñü'-]*(?:\s+[a-zñü][a-zñü'-]*){0,6}")
HEAD = re.compile(
    r"(?:a|al|da|ya|de|por|con|para|y|en|su|sus|hacia|sobre|sin|las?|los|el|este|esa|ese|luego|hago|soy|o|si|saber|dime|que|muy|ver|porfavor|desde|tipo)\b"
)
ACTION = re.compile(r"(?:[a-z]{2,}(?:ar|er|ir)(?:me|lo|la)?|ir|ver|dar)\b")
# Unmarked multiword fragments need a noun complement or a common
# appointment head. Commands and single-word labels do not require a lexicon.
SAFE_MULTI = re.compile(
    r"(?:clase|consulta|partido|sesion|revision|cena|comida|cafe|cita|reunion|viaje|evento|entreno|entrenamiento|fiesta|cumpleanos|paseo|examen|terapia|llamada|turno|partida|curso|practica|visita|cine|yoga|trabajo|boda|taller|videollamada|corte|plan|carrera|recogida|almuerzo|concierto|ensayo|tutoria|merienda|reconocimiento|entrega|gimnasio|analisis|tiempo|actividad|futbol|reparacion|baile|prueba|vuelo|fisio|control)\b"
)
STRIP = " \t,.:–-¡!"


def trim(n, a, b):
    while a < b and n[a] in STRIP:
        a += 1
    while b > a and n[b - 1] in STRIP:
        b -= 1
    return a, b


def options(c, raw):
    """Unmarked 1–12 in a spoken fragment has two possible readings."""
    if c.part:
        if c.hour > 12 and ("manana" in c.part or "madrugada" in c.part):
            return []
        if "mediodia" in c.part and 1 <= c.hour <= 3:
            return [f"{c.hour + 12:02}:{c.minute:02}"]
        if "noche" in c.part and c.hour < 6:
            return []
        return [c.value()]
    if c.hour > 12 or c.hour == 0 or c.marked or ":" in raw or re.search(r"\bh(?:oras?)?$", raw):
        return [c.value()]
    second = (c.hour + 12) % 24
    return [c.value(), f"{second:02}:{c.minute:02}"]


def span(n, start, end, clock):
    """Return one remaining contiguous title and non-overlapping date evidence."""
    date = None
    a, b = trim(n, start, end)
    if a >= b:
        return None
    marks = []
    prefix = PREFIX.match(n, a, b)
    explicit = prefix.end() > a
    if explicit:
        a = prefix.end()
    repeat = REPEAT.search(n, a, b)
    for match in DATE.finditer(n, a, b):
        if repeat and match.start() < repeat.end() and match.end() > repeat.start():
            continue
        if clock.start <= match.start() < clock.end:
            continue
        if re.search(r"\b(?:de|por) la\s*$", n[max(a, match.start() - 10) : match.start()]):
            continue
        if date:
            return None
        date = match
    if repeat and date:
        return None
    if date or repeat:
        x = date or repeat
        marks.append((x.start(), x.end()))
    marks.append((clock.start, clock.end))
    before = re.search(
        r"\b(?:por la (?:manana|tarde|noche)|a mediodia|de madrugada)\b", n[a : clock.start]
    )
    if before:
        if clock.part and clock.part.split()[-1] != before[0].split()[-1]:
            return None
        clock.part = before[0]
        marks.append((a + before.start(), a + before.end()))
    chunks = []
    for left, right in sorted(marks):
        aa, bb = trim(n, a, left)
        if aa < bb and n[aa:bb] not in ("para", "el", "a", "el proximo"):
            chunks.append((aa, bb))
        a = right
    aa, bb = trim(n, a, b)
    if aa < bb:
        chunks.append((aa, bb))
    if len(chunks) != 1:
        return None
    a, b = chunks[0]
    prefix = PREFIX.match(n, a, b)
    if prefix.end() > a:
        explicit = True
        a = prefix.end()
    article = re.match(r"(?:la|el|mi) ", n[a:b])
    if article and (explicit or SAFE_MULTI.match(n[a + article.end() : b])):
        a += article.end()
    label = n[a:b]
    if not 2 <= len(label) <= 62 or not LABEL.fullmatch(label) or BLOCK.search(label):
        return None
    if HEAD.match(label) or re.search(
        r"\b(?:a|con|el|la|de|para|en|al|y|por|que|del|sobre|desde)$", label
    ):
        return None
    if " " in label and not (
        explicit
        or ACTION.match(label)
        or SAFE_MULTI.match(label)
        or re.match(r"[a-z]+ (?:de|con|en|del|para|al) ", label)
    ):
        return None
    return a, b, date, repeat


def bare(text):
    if not 4 <= len(text) <= 240 or re.search(r'[¿?«»"“”#/@=]', text):
        return None
    n = fold_offsets(text)
    if REPORT.search(n) or GUARD.search(n):
        return None
    cs = clocks(n)
    if not 1 <= len(cs) <= 5:
        return None
    cuts = []
    for first, second in zip(cs, cs[1:]):
        seps = list(LINK.finditer(n, first.end, second.start))
        if len(seps) != 1:
            return None
        cuts.append(seps[0])
    rows = []
    for i, c in enumerate(cs):
        start = cuts[i - 1].end() if i else 0
        stop = cuts[i].start() if i < len(cuts) else len(n)
        row = span(n, start, stop, c)
        if not row:
            return None
        a, b, date, repeat = row
        vals = options(c, n[c.source : c.end])
        if not vals:
            return None
        r = record(
            text, a, b, "firm" if len(vals) == 1 else "possible", source_rule="short_appointment"
        )
        if date:
            r["fields"]["date"] = [text[date.start() : date.end()]]
            add_e(r, text, date.start(), date.end(), "date")
        if repeat:
            day = re.search(DAY, repeat[0])
            r["fields"]["repeat"] = ["cada semana"] if day else ["todos los días"]
            if day:
                r["fields"]["days"] = [text[repeat.start() : repeat.end()]]
            add_e(r, text, repeat.start(), repeat.end(), "repeat")
        if len(vals) == 1:
            r["fields"]["time"] = vals
        else:
            r.update(
                short_clock=True,
                schedule_unresolved=True,
                clock_choices=vals,
                tentative_schedule={"time": vals},
            )
        add_e(r, text, c.source, c.end, "time_candidate" if len(vals) > 1 else "time")
        if c.revised:
            add_e(r, text, c.start, c.source, "superseded_clock")
        rows.append(r)
    return rows


# Conditional compact plans are individually scoped. Exclude an imperative
# after a condition or a second event inside the conditional clause.
LEAD = re.compile(r"^\s*((?:si|cuando|en cuanto|siempre que)\s+[^,;.!?\n]{2,78})\s*,\s*(.+)$")
TAIL = re.compile(r"^(.+?)\s*,?\s+((?:si|cuando|en cuanto|siempre que)\s+[^,;.!?\n]{2,78})[.! ]*$")


def parse(text):
    if not 4 <= len(text) <= 240:
        return None
    n = fold_offsets(text)
    if re.search(r'[¿?«»"“”#/@=]', text) or REPORT.search(n):
        return None
    m = LEAD.fullmatch(n)
    action, condition = (2, 1) if m else (1, 2)
    if not m:
        m = TAIL.fullmatch(n)
    if not m:
        return bare(text)
    if clocks(m[condition]) or re.search(
        r"\b(?:luego|despues|pero|borra|cancela|confirma|apuntes|anotes|no me|no quiero|olvida|si no se|si acaso)\b",
        m[condition],
    ):
        return None
    start, stop = m.span(action)
    rows = bare(text[start:stop])
    if not rows or len(rows) != 1:
        return None
    row = rows[0]
    for item in [row] + row["evidence"]:
        item["source"] = [i + start for i in item["source"]]
    left, right = m.span(condition)
    right = left + len(n[left:right].rstrip())
    row.update(condition=text[left:right], state="conditional", condition_source=[left, right])
    add_e(row, text, left, right, "condition")
    return rows


def supplement(text, p):
    rows = parse(text)
    if not rows:
        return p
    if any(p.get(k) for k in ("modifications", "excluded", "preferences")):
        return p
    if p.get("pending"):
        # A previous pass can know that an event is conditional while
        # treating an unmarked hour as early morning. Keep both readings.
        if (
            len(p["pending"]) == len(rows) == 1
            and rows[0].get("short_clock")
            and rows[0].get("condition")
        ):
            old = p["pending"][0]
            if (
                isinstance(old.get("condition"), str)
                and norm(old["title"]) == norm(rows[0]["title"])
                and norm(old["condition"]) == norm(rows[0]["condition"])
                and len(old["fields"].get("time", [])) == 1
                and old["fields"]["time"][0] in rows[0]["clock_choices"]
            ):
                p = deepcopy(p)
                item = p["pending"][0]
                item["fields"].pop("time")
                for k in (
                    "short_clock",
                    "clock_choices",
                    "tentative_schedule",
                    "schedule_unresolved",
                ):
                    item[k] = rows[0][k]
                for e in item["evidence"]:
                    if e["field"] == "time":
                        e["field"] = "time_candidate"
        return p
    for q in p.get("tasks", []) + p.get("habits", []):
        # Never flatten structured conditions, free-standing durations, ranges
        # or a date or recurrence the local grammar did not also account for.
        if (
            q.get("condition")
            or q.get("alternatives")
            or q.get("schedule_unresolved")
            or q.get("suggested_time")
            or q.get("relative_to")
        ):
            return p
        linked = [
            r
            for r in rows
            if q.get("source")
            and q["source"][0] < r["source"][1]
            and q["source"][1] > r["source"][0]
        ]
        if len(linked) != 1 or set(q["fields"]) - set(linked[0]["fields"]) - {"time", "period"}:
            return p
        if (
            q.get("state") == "habit"
            and not linked[0]["fields"].get("repeat")
            and not PREFIX.match(norm(text)).end()
            and not re.fullmatch("estudio|entreno|cocino|leo|corro", norm(linked[0]["title"]))
        ):
            return p
    result = deepcopy(p)
    result.update(
        tasks=[r for r in rows if r["state"] == "firm"],
        pending=[r for r in rows if r["state"] != "firm"],
        habits=[],
        review=[],
        unassigned=[],
        review_candidates=[],
    )
    return result
