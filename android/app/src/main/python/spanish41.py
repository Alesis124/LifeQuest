"""Refinements for spoken Spanish. All spans address the original turn.
The model still proposes the activities. Reconcile only local, unambiguous scopes.
"""

import re
from copy import deepcopy

from dialogue8 import RISK
from discourse_dev import DAYN, DAYS, add_e, evidence, infinitive, record, remove_field
from planning40 import CLOCK, HOURS, MIN, remap
from scope37 import clocks
from scoped import fold_offsets
from short38 import options
from text_features import norm

DAY = r"(?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)"
DATE = r"(?:pasado manana|manana|hoy|(?:este |el )" + DAY + r")"
SENTENCE = re.compile(r"[^.!?;\n]+")
OMIT = (
    r"[, ]+(?:menos|salvo|excepto|quitando) (?P<skip>(?:los |el )?(?:"
    + DAY
    + r"|fines? de semana)(?:(?:, | y | ni )(?:los |el )?"
    + DAY
    + r"){0,5})"
)
WEEK = re.compile(
    r"\b(?:de (?P<start>" + DAY + r") a (?P<end>" + DAY + r")|"
    r"(?P<weekend>(?:los |cada )?fines? de semana)|"
    r"(?P<work>los dias (?:laborables|entre semana)|entre semana)|"
    r"(?P<daily>todos los dias|cada dia|a diario|diariamente))(?:" + OMIT + r")?\b"
)
CORRECT = re.compile(
    r"[, …-]+(?:(?:no|perdon|espera|un momento|rectifico|corrijo|mejor|queria decir|quise decir|digo|bueno)[, …-]+){1,5}"
)
FORMAL = re.compile(
    r"\b(?:por favor|debo|debere|tengo que|quisiera|ruego|recuerde|recuerdame|anote|apunte|apuntame|necesito)\b"
)
CAUTION = re.compile(
    r'\b(?:no|ni|tampoco|sin|quiza|igual|si|puede que|a lo mejor|tal vez|ejemplo|descarta|olvida|cancela|borra|ignora|dudo|salvo que)\b|["«»¿?“”]'
)
HH = r"(?:[01]?\d|2[0-3]):[0-5]\d"
STRICT_TIME = re.compile(r"\b" + HH + r"\b")
IF = re.compile(
    r"^(?:(?:oye|mira|bueno|vale|pues|bro)[, ]+)*(?P<cond>si (?:no llueve|escampa|hace (?:buen tiempo|sol)|me da tiempo|puedo|tengo tiempo|deja de llover)|cuando escampe|en cuanto escampe)\b"
)
FALLBACK = re.compile(
    r"[, .]+(?:y )?(?:si no|de lo contrario)[, ]+(?:(?:lo|la) (?:dejo|dejamos|paso|pasamos) )?(?:(?:para|pa) )?(?P<day>"
    + DATE
    + r")\s*[.!]*$"
)
CHOICE = re.compile(
    r"^(?:(?:oye|mira|pues|bueno|vale)[, ]+)*(?:no se si|estoy dudando entre|estoy entre|no tengo claro si|no se si quiero) (?P<x>(?:[a-z]+(?:ar|er|ir)(?:me)?|ir)\b[^.,;?!]{0,80}?) (?:o|u|y) (?P<y>(?:[a-z]+(?:ar|er|ir)(?:me)?|ir)\b[^.,;?!]{0,80}?)(?P<tail>(?: (?:hoy|manana|pasado manana|el "
    + DAY
    + r"|por la (?:tarde|manana|noche)|a las? (?:"
    + HH
    + r"|1[0-2]|[1-9])(?: de la (?:tarde|manana|noche))?)){0,3})[.!]*$"
)


def weekdays(m):
    def index(s):
        return DAYN.index(s.rstrip("s") if s in ("sabados", "domingos") else s)

    if m["start"]:
        a, b = index(m["start"]), index(m["end"])
        values = [(a + i) % 7 for i in range((b - a) % 7 + 1)]
    elif m["weekend"]:
        values = [5, 6]
    elif m["work"]:
        values = range(5)
    else:
        values = range(7)
    skipped = m["skip"] or ""
    skip = {index(s) for s in re.findall(DAY, skipped)}
    if "semana" in skipped:
        skip.update((5, 6))
    return [DAYS[i] for i in values if i not in skip]


def spoken(m, part):
    hour = HOURS.get(m["h"]) or int(m["h"])
    minute = MIN.get(m["m"], 0)
    if part in ("noche", "tarde") and hour < 12:
        hour += 12
    elif hour == 12 and part in ("madrugada", "noche"):
        hour = 0
    if m["link"] == "menos":
        hour = (hour - 1) % 24
        minute = 60 - minute
    return f"{hour:02}:{minute:02}"


def changes(n):
    # The same words can express a real condition at the start of a clause.
    for phrase in SENTENCE.finditer(n):
        sentence = phrase[0]
        end = re.search(r",\s*si es posible\s*$", sentence)
        if (
            end
            and STRICT_TIME.search(sentence)
            and FORMAL.search(sentence)
            and not CAUTION.search(sentence[: end.start()])
        ):
            yield phrase.start() + end.start(), phrase.end(), " "
        if (
            not re.search(r"\b(?:por|de) la (?:manana|tarde|noche)\b", sentence)
            and "a las" not in sentence
        ):
            continue
        seq = [
            m
            for m in CLOCK.finditer(n, phrase.start(), phrase.end())
            if n[m.end() : m.end() + 1] != ":"
        ]
        for left, right in zip(seq, seq[1:]):
            middle = n[left.end() : right.start()]
            if CORRECT.fullmatch(middle) and (left["p"] or right["p"]):
                yield left.start(), right.end(), "a las " + spoken(right, right["p"] or left["p"])
            elif (
                left["p"]
                and not right["p"]
                and re.search(r"\by (?:luego )?$", middle)
                and 0 < len(middle) < 105
                and not re.search(
                    r"\b(?:otro|dia|noche|manana|madrugada|tarde|hasta|pero)\b", middle
                )
                and right[0].startswith("a la")
                and re.match(r"\s+\w+(?:ar|er|ir)\b", n[right.end() :])
            ):
                first, last = spoken(left, left["p"]), spoken(right, left["p"])
                if 0 < int(last[:2]) - int(first[:2]) <= 5:
                    yield right.start(), right.end(), "a las " + last
        # A time in an interruption can have a different format than the replacement.
    if n.startswith(("no se si ", "estoy entre ", "estoy dudando entre ", "no tengo claro si ")):
        for m in CLOCK.finditer(n):
            if m["p"]:
                yield m.start(), m.end(), "a las " + spoken(m, m["p"])
    for m in re.finditer(r"\bpa(?:ra)?l (?=" + DAY + r"\b)", n):
        yield m.start(), m.end(), "para el "
    for m in re.finditer(r"\bpa (?=manana\b)", n):
        yield m.start(), m.end(), "para "
    for m in re.finditer(
        r"\b(?:a las? )?" + HH + r"[, ]+(?:perdon|rectifico|digo|no, espera)[, ]+(?=a las? )", n
    ):
        if CLOCK.match(n, m.end()) and CLOCK.match(n, m.end())["p"]:
            yield m.start(), m.end(), " "
    m = re.match(r"^(?:las |mis )?pastillas (?=a las? )", n)
    if (
        m
        and re.fullmatch(r"[a-z0-9 ,:.]+", n)
        and len(n) < 152
        and len(list(CLOCK.finditer(n))) == 2
        and CORRECT.search(n[m.end() :])
        and re.search(r"\b(?:perdon|espera|rectifico|digo|mejor)\b", n)
        and not re.search(
            r"\b(?:ni|nunca|tampoco|cancelar|ignora|ejemplo|borra|olvida|apuntes)\b", n
        )
    ):
        yield m.start(), m.end(), "apúntame tomar las pastillas "
    # "Pon la lavadora y a las diez tender ... pero lo de tender solo si ..."
    pair = re.fullmatch(
        r"(a las? [^,;.]{1,39}?) (pon|haz|saca|recoge) ([^,;.]{1,48}?) y (a las? [^,;.]{1,38}?) (\w+(?:ar|er|ir)) ([^,;.]{1,48}?),? pero lo de \5 (?:solo )?(si [^,;.]+)[.]?",
        n,
    )
    if pair and not CAUTION.search(n[: pair.end(6)]):
        yield (
            pair.start(2),
            pair.end(2),
            "tengo que "
            + {"pon": "poner", "haz": "hacer", "saca": "sacar", "recoge": "recoger"}[pair[2]],
        )
        yield pair.end(6), pair.start(7), " solo "


def rewrite(t, edits):
    # Piecewise map extends the original offset map through nested rewrites.
    result = []
    bounds = [0]
    prev = 0
    for a, b, v in sorted(edits):
        if a < prev:
            continue
        result.extend((t[prev:a], v))
        bounds.extend(range(prev + 1, a + 1))
        bounds.extend(a + round((b - a) * i / len(v)) for i in range(1, len(v) + 1))
        prev = b
    result.append(t[prev:])
    bounds.extend(range(prev + 1, len(t) + 1))
    return "".join(result), bounds


def move(p, row, group, state):
    for k in ("tasks", "pending", "habits"):
        p[k] = [r for r in p[k] if r is not row]
    row["state"] = state
    p[group].append(row)


def assign(row, t, k, vals, a, b):
    remove_field(row, k)
    row["fields"][k] = vals
    add_e(row, t, a, b, k)


def condition(p, row, t, a, b):
    move(p, row, "pending", "conditional")
    row["condition"] = t[a:b]
    row["condition_source"] = [a, b]
    remove_field(row, "condition")
    add_e(row, t, a, b, "condition")


def reconcile(t, p):
    n = fold_offsets(t)
    rows = sorted(p["tasks"] + p["habits"] + p["pending"], key=lambda x: x["source"][0])
    if not rows:
        return
    for sentence in SENTENCE.finditer(n):
        a, b = sentence.span()
        part = n[a:b]
        local = [r for r in rows if a <= r["source"][0] < b]
        if not local or len(part) > 550:
            continue
        if (
            not re.search(r'[«»"¿?“”]|\b(?:no|ni|nunca|quiza|dudo|ignora|ejemplo)\b', part)
            and not p["excluded"]
        ):
            # One spoken date preceding a coordinated list is a shared anchor.
            dates = [
                m
                for m in re.finditer(r"\b" + DATE + r"\b", part)
                if not re.search(r"(?:\bla|\bcada|\blas|\besta) $", part[: m.start()])
            ]
            if (
                len(dates) == 1
                and len(local) > 1
                and a + dates[0].end() <= local[0]["source"][0]
                and not re.search(
                    r"\b(?:pero|aunque|si|cuando|otro dia|excepto|menos|todas?|todos?|cada|o|despues de)\b",
                    part,
                )
                and all(r["state"] == "firm" or r.get("short_clock") for r in local)
            ):
                anchor = dates[0]
                for r in local:
                    if not set(r["fields"]).intersection(("date", "repeat", "days")) and not r.get(
                        "condition"
                    ):
                        assign(
                            r,
                            t,
                            "date",
                            [t[a + anchor.start() : a + anchor.end()].lower()],
                            a + anchor.start(),
                            a + anchor.end(),
                        )
            times = clocks(part)
            # A single repeated action must yield editable, separate occurrences.
            if len(local) == 1 and 2 <= len(times) <= 8:
                r = local[0]
                vals = [c.value() for c in times]
                links = [part[u.end : v.start].strip() for u, v in zip(times, times[1:])]
                if (
                    r["state"] == "firm"
                    and r["fields"].get("time") == vals
                    and all(len(options(c, part[c.source : c.end])) == 1 for c in times)
                    and not set(r["fields"]).intersection(("end_time", "time_window"))
                    and not r.get("condition")
                    and not r.get("alternatives")
                    and not re.search(
                        r"\b(?:desde|hasta|entre|salvo|de las|de la una|a partir|excepto|mejor|antes|despues)\b",
                        part,
                    )
                ):
                    if len(vals) == 2 and links == ["o"]:
                        move(p, r, "pending", "possible")
                        remove_field(r, "time")
                        r.update(
                            short_clock=True,
                            schedule_unresolved=True,
                            clock_choices=vals,
                            tentative_schedule={"time": vals},
                        )
                        for c in times:
                            add_e(r, t, a + c.source, a + c.end, "clock_choices")
                    elif all(x in {",", "y", ", y"} for x in links):
                        idx = p["tasks"].index(r)
                        copies = []
                        for c, v in zip(times, vals):
                            if v in [q["fields"]["time"][0] for q in copies]:
                                continue
                            q = deepcopy(r)
                            assign(q, t, "time", [v], a + c.source, a + c.end)
                            copies.append(q)
                        p["tasks"][idx : idx + 1] = copies
            if (
                len(local) > 1
                and len(times) == len(local)
                and all(c.start <= r["source"][0] - a for c, r in zip(times, local))
                and all(a + c.start >= prev["source"][1] for prev, c in zip(local, times[1:]))
                and all(r["state"] == "firm" for r in local)
                and all(len(options(c, part[c.source : c.end])) == 1 for c in times)
                and not re.search(r"\b(?:entre|hasta|desde|o|si|pero|mejor|perdon)\b", part)
            ):
                for r, c in zip(local, times):
                    if not r["fields"].get("end_time"):
                        assign(r, t, "time", [c.value()], a + c.source, a + c.end)
        for r in local:
            start, end = r["source"]
            if (
                re.search(r" y$", n[start:end])
                and re.match(r"\s+a las?\b", n[end:])
                and len(local) > 1
            ):
                r["source"] = [start, end - 2]
                r["text"] = t[start : end - 2]
                r["title"] = re.sub(r" y$", "", r["title"])
                if r.get("interpretation"):
                    r["interpretation"] = re.sub(r" y$", "", r["interpretation"])


GLOBAL_STOP = re.compile(
    r"\b(?:no (?:me )?(?:apuntes|anotes|guardes|pongas|agendes|registres) (?:nada|ninguna tarea)(?: de (?:esto|lo (?:anterior|que (?:te )?(?:he dicho|acabo de decir|voy a decir))))?|"
    r"no (?:quiero|hace falta) que (?:me )?(?:apuntes|anotes|guardes) nada|"
    r"no (?:crees|anadas) (?:nada|ninguna tarea))(?: (?:aun|todavia|por ahora|de momento|por favor))?[, .!]*$"
)
LAST_STOP = re.compile(
    r"(?:^|[, .]+)(?:pero |mejor )?no (?:me )?(?:lo|la|eso|esto) (?:apuntes|anotes|agendes|pongas|guardes)(?: (?:aun|todavia|por ahora|de momento|por favor))?[, .!]*$"
)


def veto(n, plan):
    # Only the current dictation is affected. Earlier drafts stay untouched.
    if GLOBAL_STOP.search(n) or re.match(
        r"^no (?:me )?(?:apuntes|anotes|guardes) nada de lo que (?:te )?voy a decir[.:, ]", n
    ):
        for k in ("tasks", "pending", "habits", "preferences", "modifications"):
            plan[k] = []
        plan["veto41"] = True
        return True
    stop = LAST_STOP.search(n)
    if stop:
        rows = [r for k in ("tasks", "habits", "pending") for r in plan[k]]
        if not rows:
            plan["veto41"] = True
            return True
        target = max(rows, key=lambda x: x["source"][0])
        # "Lo de X no lo apuntes" is scoped to X. The original model may
        # already have excluded X, so don't remove the preceding proposal.
        after = n[target["source"][1] : stop.start()]
        if any(
            q.get("source", [0])[0] >= target["source"][1] for q in plan["excluded"]
        ) or re.search(
            r"\b(?:lo de|en cuanto a|eso de|ya (?:esta|lo|la)|respecto a)\b|[.;!?]\s*\w", after
        ):
            return False
        if target["source"][0] < stop.start():
            for k in ("tasks", "pending", "habits"):
                plan[k] = [
                    r
                    for r in plan[k]
                    if r is not target
                    and not any(
                        x["source"][0] <= target["source"][0] < x["source"][1]
                        for x in r.get("alternatives", [])
                    )
                ]
            if not any(plan[k] for k in ("tasks", "pending", "habits")):
                plan["veto41"] = True
                return True
    return False


def analyze(t, previous):
    n = fold_offsets(t)
    if not t or re.search(RISK, n) or re.search(r'[«»"“”]', n):
        return previous(t)
    # Restrict structural expansion to standalone requests. Never rewrite a
    # whole free-form paragraph as a single task.
    rewrites = list(changes(n))
    matches = [m for m in WEEK.finditer(n) if not m["daily"] or m["skip"]]
    week = (
        matches[0]
        if len(matches) == 1
        and len(n) < 300
        and not re.search(
            r"\b(?:no|nunca|ignora|ejemplo|anula|olvida|dudo|si|o|pero|tambien|igual|quiza)\b", n
        )
        else None
    )
    if week and re.search(
        r"\b(?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?|festivos?|feriados?|excepto|salvo|menos (?:el |los |las )|cada|diariamente|todos los dias)\b",
        n[: week.start()] + " " + n[week.end() :],
    ):
        week = None
    if week and weekdays(week):
        rewrites.append((*week.span(), "todos los días"))
    else:
        week = None
    clean, bounds = rewrite(t, rewrites)
    folded = fold_offsets(clean)
    cond = IF.match(folded)
    fallback = FALLBACK.search(folded) if cond else None
    condition_edits = []
    if (
        cond
        and len(n) < 320
        and not re.search(
            r"\b(?:no (?!llueve|lo dejo|la dejo)|nunca|ignora|olvida|cancelar|ejemplo|ni|tampoco|anula)\b|[¿?]",
            folded,
        )
    ):
        if fallback:
            condition_edits.append((*fallback.span(), "."))
        front = folded[cond.end() : fallback.start() if fallback else len(clean)]
        convert = re.match(
            r"[, ]*(?:(?:manana|hoy|por la tarde|por la manana|por la noche)[, ]+){0,2}(?P<verb>(?:(?:me )?paso por (?:el |la )?|voy (?:a la |al? )))",
            front,
        )
        if convert and re.fullmatch(r"[^;?!\.]+[\.!]?", front):
            a, b = (cond.end() + x for x in convert.span("verb"))
            replacement = "tengo que ir " + (
                "al "
                if convert["verb"].endswith(("el ", "al "))
                else "a la "
                if convert["verb"].endswith("la ")
                else "a "
            )
            condition_edits.append((a, b, replacement))
    else:
        cond = fallback = None
    message, inner = rewrite(clean, condition_edits)
    p = previous(message)
    if veto(fold_offsets(message), p):
        remap(p, [bounds[i] for i in inner], t, 0)
        return p
    if p.get("segmented"):
        remap(p, [bounds[i] for i in inner], t, 0)
        return p
    if condition_edits:
        remap(p, inner, clean, 0)
    reconcile(clean, p)
    rows = p["tasks"] + p["habits"] + p["pending"]
    if (
        cond
        and condition_edits
        and 1 <= len(rows) <= 2
        and not p["excluded"]
        and not p["modifications"]
    ):
        rows.sort(key=lambda r: r["source"][0])
        r = rows[0]
        if (
            len(rows) == 2
            and folded[r["source"][1] : rows[1]["source"][0]].strip() == "a"
            and not rows[1].get("condition")
        ):
            q = rows.pop()
            for group in ("tasks", "habits", "pending"):
                p[group] = [x for x in p[group] if x is not q]
            r["title"] += " a " + q["title"]
            r["source"] = [r["source"][0], q["source"][1]]
            r["text"] = clean[slice(*r["source"])]
            r["fields"].update(q["fields"])
        for r in rows:
            if r.get("condition") and not norm(r["condition"]).startswith(cond["cond"]):
                continue
            condition(p, r, clean, *cond.span("cond"))
            if fallback:
                span = fallback.span("day")
                if bounds[span[0]] > 0 and n[bounds[span[0]] - 2 : bounds[span[0]] + 2] == "pal ":
                    span = (span[0] + 3, span[1])
                r["tentative_date"] = evidence(clean, *span, "tentative_date")
    if week:
        k = folded.index("todos los dias")
        stop = k + len("todos los dias")
        if (
            not rows
            or p["excluded"]
            or p["modifications"]
            or any(
                r["state"] != "firm"
                or r.get("condition")
                or r["fields"].get("date")
                or re.search(r"[.!?;\n]", folded[min(k, r["source"][0]) : max(k, r["source"][0])])
                for r in rows
            )
            or (len(rows) > 1 and k > min(q["source"][0] for q in rows))
        ):
            return previous(t)
        for r in rows:
            assign(r, clean, "days", weekdays(week), k, stop)
            assign(r, clean, "repeat", ["cada semana"], k, stop)
    if (
        len(rows) <= 2
        and len(clean) < 240
        and not (p["excluded"] or p["modifications"] or p["preferences"])
    ):
        alternatives(clean, folded, p, rows)
    if rewrites:
        remap(p, bounds, t, 0)
    return p


def alternatives(t, n, p, rows):
    """Two explicitly undecided activities, possibly with a shared day/hour."""
    m = CHOICE.fullmatch(n)
    if not m or not (" o " in n or " entre " in n):
        return
    both = m["x"] + " " + m["y"]
    if (
        CAUTION.search(both)
        or not all(infinitive(m[k]) for k in ("x", "y"))
        or re.search(
            r"\b(?:a las?|hoy|manana|y|o|debo|tengo que|pero|cuando|borra|anula|elimina|cancelar|ejemplo|puedo|apuntes nada|ayer)\b|[\d:]",
            both,
        )
    ):
        return
    if len(rows) == 2:
        rows.sort(key=lambda r: r["source"][0])
        if any(
            r.get("condition") or r["source"][0] != m.start(k) for r, k in zip(rows, ("x", "y"))
        ):
            return
        dup = rows.pop()
        for k in ("tasks", "pending", "habits"):
            p[k] = [x for x in p[k] if x is not dup]
    if rows and (
        rows[0].get("condition") or rows[0].get("short_clock") or rows[0].get("method_options")
    ):
        return
    row = rows[0] if rows else record(t, *m.span("x"), "possible", source_rule="choice41")
    move(p, row, "pending", "possible")
    row["alternatives"] = [
        dict(text=t[slice(*m.span(k))], source=list(m.span(k))) for k in ("x", "y")
    ]
    row["title"] = row["alternatives"][0]["text"]
    row["source"] = row["alternatives"][0]["source"][:]
    row["text"] = row["title"]
    start = m.start("tail")
    for match in re.finditer(r"\bpor la (?:manana|tarde|noche)\b|\b" + DATE + r"\b", m["tail"]):
        a, b = start + match.start(), start + match.end()
        assign(row, t, "period" if match[0].startswith("por la") else "date", [t[a:b]], a, b)
    for c in clocks(m["tail"]):
        a, b = start + c.source, start + c.end
        vals = options(c, n[a:b])
        if len(vals) == 1:
            assign(row, t, "time", vals, a, b)
        else:
            remove_field(row, "time")
            row.update(schedule_unresolved=True, tentative_schedule={"time": vals})
            add_e(row, t, a, b, "tentative_schedule")
