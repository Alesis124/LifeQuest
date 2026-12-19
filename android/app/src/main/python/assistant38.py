"""User-facing Spanish conversation. All edits stay in the temporary dialogue."""

import re
from copy import deepcopy
from datetime import date, timedelta

from assistant10 import Dialogue10, clean
from assistant17 import Assistant17
from catalog9 import DAYS
from conversation26 import title
from conversation36 import tasks_only
from scope37 import clocks
from scoped import fold_offsets
from short38 import options, parse, supplement
from text_features import norm

# An introductory routine is evidence for habits. If the person explicitly
# asks for tasks, timed responsibilities in that routine remain visible.
RESPONSIBILITY = re.compile(
    r"^(?:cocinar|preparar (?:la |el )?(?:comida|cena|almuerzo|desayuno)|"
    r"estudiar|trabajar|repasar|limpiar|fregar|regar|ordenar|comprar|lavar (?:la ropa|los platos)|"
    r"entrenar|ir (?:a clase|al gimnasio|al trabajo)|llevar|recoger|"
    r"(?:sacar|pasear|alimentar|dar de comer) (?:otra vez |de nuevo )?(?:al? |a mi |a mis |al? los )?(?:perr\w*|gat\w*|mascot\w*)|"
    r"poner (?:una |la )?(?:lavadora|mesa)|hacer (?:la compra|los deberes|la cama))\b"
)
SHOW_ALL = re.compile(
    r"(?:(?:ensename|muestra(?:me)?|incluye|ver|quiero ver|dime) (?:tambien )?(?:los |mis )?(?:habitos|rutinas)|(?:muestrame |ver )?(?:toda la rutina|todo el borrador)|tambien los habitos|incluye la rutina)"
)
ONLY = re.compile(
    r"(?:(?:ensename|muestra(?:me)?|ver|quiero ver|dime) )?(?:solo|solamente|unicamente) (?:las |mis )?tareas"
)
PART = re.compile(
    r"(?:(?:de|por) la |en la |la |del? )?(manana|tarde|noche|madrugada|mediodia|medianoche)"
)
SELECT = re.compile(r"(?:elijo|me quedo con|prefiero|escoge|elige|selecciona) (.+)")
SKIP = re.compile(
    r"(?:no|mejor no|olvidalo|descartalo|cancelalo|cancelala|no lo apuntes|no la apuntes|ninguna|ninguna de las dos)"
)


def refine(text, p):
    p = deepcopy(supplement(text, p))
    if re.search(
        r"\b(?:ni (?:siquiera )?tengo (?:hora ni dia|dia ni hora) fij[oa]|sin fecha fija|sin dia (?:ni hora )?fij[oa])\b",
        norm(text),
    ):
        targets = [
            r
            for r in p.get("pending", [])
            if r.get("tentative_schedule", {}).get("date") and r.get("condition")
        ]
        if len(targets) == 1:
            target = targets[0]
            target["no_fixed_date"] = True
            target.pop("tentative_schedule", None)
            target.pop("schedule_unresolved", None)
    if not tasks_only(text):
        return p
    for r in list(p.get("habits", [])):
        name = norm(title(r))
        f = r["fields"]
        if not (f.get("time") or f.get("days") or f.get("repeat") or f.get("period")):
            continue
        if not RESPONSIBILITY.match(name):
            continue
        pending = any(
            r.get(key)
            for key in ("alternatives", "schedule_unresolved", "condition", "suggested_time")
        )
        p["habits"].remove(r)
        r["state"] = "possible" if pending else "firm"
        p["pending" if pending else "tasks"].append(r)
    for key in ("tasks", "pending"):
        p.setdefault(key, []).sort(key=lambda r: r.get("source") or [len(text)])
    # Keep the afternoon on its own "other days" alternative. A previous
    # class's specific 18:30 does not apply to a different activity.
    n = fold_offsets(text)
    for r in p["pending"]:
        if not r.get("source") or not r.get("alternatives"):
            continue
        pos = r["source"][0]
        before = n[max(0, pos - 220) : pos]
        m = re.search(
            r"\b(por la (?:manana|tarde|noche))\b[^.!?;\n]*\b(?:los (?:otros|demas) dias|el resto de (?:los )?dias)\b[^.!?;\n]*$",
            before,
        )
        if not m or r["fields"].get("time") or r["fields"].get("period"):
            continue
        start = max(0, pos - 220) + m.start(1)
        end = start + len(m[1])
        r["fields"]["period"] = [text[start:end]]
        r["evidence"].append({"field": "period", "source": [start, end], "text": text[start:end]})
        # The speaker may mean weekdays only. Retain the prior model's
        # inferred set as a possibility, without claiming weekend commitments.
        if r["fields"].get("days") and len(r["fields"]["days"]) > 1:
            r["unspecified_days"] = r["fields"].pop("days")
            r["fields"].pop("repeat", None)
    return p


class Dialogue38(Dialogue10):
    task_view = False
    group_order = ("tasks", "pending", "habits", "preferences")

    def active(self, statuses=None):
        rows = super().active(statuses)
        if self.task_view and (not statuses or "habit" in statuses and len(statuses) > 1):
            return [q for q in rows if q["status"] != "habit"]
        return rows

    def apply(self, act, ids, delta=None):
        if act == "confirm" and any(
            self.items[i].get("details", {}).get("alternatives") for i in ids
        ):
            return self.result(
                "clarify", "Antes de aceptar, elige una de las alternativas por su nombre."
            )
        if act == "confirm" and any(
            self.items[i].get("details", {}).get("unspecified_days") for i in ids
        ):
            return self.result("clarify", "Indica primero los días concretos.")
        if act == "confirm" and any(self.items[i].get("details", {}).get("condition") for i in ids):
            return self.result(
                "clarify", "La actividad depende de una condición. Se mantiene pendiente."
            )
        return super().apply(act, ids, delta)

    def add_dictation(self, text, n, explicit_add=False):
        result = super().add_dictation(text, n, explicit_add)
        if result["kind"] == "add":
            if tasks_only(text):
                self.task_view = True
            elif any(
                r["status"] == "habit" and r["id"] in result["changed"] for r in result["items"]
            ):
                self.task_view = False
        return result


def short_reply(a, text, n):
    d = a.dialogue
    todo = [q for q in d.active({"pending"}) if q.get("details", {}).get("short_clock")]
    if not todo or not n or len(n) > 128 or re.search(r'[¿?«»"“”]', text):
        return None
    original = fold_offsets(text)
    head = re.match(
        r"\s*(?:(?:vale|mejor|perfecto|perdon|prefiero|quiero|ponlo|ponla|cambialo|cambiala|cambia|elijo)[, ]+)?",
        original,
    )
    pos = head.end()
    yes = re.match(r"(?i)sí[, ]+", text[pos:])
    if yes:
        pos += yes.end()
    reply = original[pos:].strip(" .,!;")
    reply = re.sub(r"[, ]+(?:por favor|gracias)$", "", reply)
    pool = todo
    named = False
    for q in sorted(todo, key=lambda row: -len(row["title"])):
        labels = ["#" + str(q["id"]), norm(q["title"])]
        matched = next((x for x in labels if re.match(re.escape(x) + r"(?:\s|,|$)", reply)), None)
        if matched:
            named = True
            pool = [r for r in todo if matched in ("#" + str(r["id"]), norm(r["title"]))]
            pos += len(matched)
            while pos < len(text) and original[pos] in " ,":
                pos += 1
            reply = reply[len(matched) :].lstrip(" ,")
            break
    part = PART.fullmatch(reply)
    if reply == "manana":  # 'mañana' alone can be a date or a part of day
        return a.out(
            "clarify",
            "¿Quieres cambiar el día a mañana o elegir la hora de la mañana? Escribe la hora completa.",
        )
    pick = re.fullmatch(r"(?:la )?(primera|segunda)(?: opcion)?", reply)
    remove = bool(SKIP.fullmatch(reply))
    vals = None
    if not (part or pick or remove):
        if re.match(r"^(?:no se si|tal vez|quiza|igual) (?:a las? |\d+:)", reply):
            return a.out(
                "clarify",
                "Dejo la hora por decidir. Puedes indicarla más adelante en formato de 24 horas.",
            )
        explicit = re.fullmatch(
            r"(?:[01]?\d|2[0-3])(?::[0-5]\d)?(?: de la (?:manana|tarde|noche|madrugada))?", reply
        )
        source = "a las " + reply if explicit else reply
        seq = clocks(source)
        if len(seq) == 1 and seq[0].start == 0 and seq[0].end == len(source):
            vals = options(seq[0], reply)
        elif reply in (
            "si",
            "ok",
            "vale",
            "confirmo",
            "esa",
            "las dos",
            "ambas",
            "confirmar",
            "confirma",
        ):
            return a.out(
                "clarify", "Hay dos horas posibles. Indica una sola hora en formato de 24 horas."
            )
        else:
            return None
    if (
        len(pool) != 1
        or not named
        and len(d.active({"draft", "pending", "confirmed", "habit"})) > 1
        and d.focus != pool[0]["id"]
    ):
        return a.out(
            "clarify",
            "Indica el nombre o el número de la actividad junto con la hora para saber cuál quieres cambiar.",
        )
    q = pool[0]
    choices = q["details"]["clock_choices"]
    if remove:
        a._start_turn(text)
        return d.apply("cancel", [q["id"]])
    if part:
        part_name = part[1]
        parts = {
            "manana": range(5, 13),
            "tarde": range(12, 21),
            "noche": (0, 18, 19, 20, 21, 22, 23),
            "madrugada": range(0, 7),
            "mediodia": (12, 13, 14),
            "medianoche": (0,),
        }
        vals = [v for v in choices if int(v[:2]) in parts[part_name]]
    if pick:
        vals = [choices[0 if pick[1] == "primera" else 1]]
    if not vals or len(vals) != 1:
        return a.out(
            "clarify",
            f"¿Te refieres a las {choices[0]} o a las {choices[1]}? También puedes indicar otra hora en formato de 24 horas.",
        )
    d = a._start17(text)
    for k in ("clock_choices", "tentative_schedule", "short_clock", "schedule_unresolved"):
        q["details"].pop(k, None)
    q["fields"]["time"] = vals
    conditional = bool(q["details"].get("condition"))
    q["status"] = "pending" if conditional else "draft"
    q["state"] = "conditional" if conditional else "firm"
    q["last_turn"] = d.turn
    ev = {"field": "time", "source": [pos, pos + len(reply)], "text": text[pos : pos + len(reply)]}
    q["changes"].append({"turn": d.turn, "fields": {"time": vals}, "clear": [], "evidence": [ev]})
    d.focus = q["id"]
    return d.result(
        "edit",
        "He actualizado la hora. La condición sigue pendiente."
        if conditional
        else "He actualizado la hora en el mismo borrador.",
        [q["id"]],
    )


def alternative_reply(a, text, n):
    d = a.dialogue
    m = SELECT.fullmatch(n)
    if not m or re.search(r'[¿?«»"“”]', text):
        return None
    rows = [r for r in d.active({"pending", "habit"}) if r["details"].get("alternatives")]
    if not rows:
        return None
    matches = []
    for row in rows:
        for alt in row["details"]["alternatives"]:
            label = title({"title": alt["text"]})
            keys = {norm(label), norm(alt["text"])}
            for k in tuple(keys):
                keys.add(re.sub(r"^(?:ir a |voy a |la |el )", "", k))
            if m[1] in keys:
                matches.append((row, label))
    if len(matches) != 1:
        return a.out(
            "clarify",
            "Dime cuál de las alternativas eliges usando su nombre. Mantengo el borrador como está.",
        )
    row, label = matches[0]
    d = a._start17(text)
    row["title"] = label
    row["details"].pop("alternatives")
    more = bool(row["details"] or len(row["fields"].get("date", [])) > 1)
    row.update(
        status="pending" if more else "draft",
        state="possible" if more else "firm",
        last_turn=d.turn,
    )
    row["changes"].append(
        {
            "turn": d.turn,
            "fields": {},
            "clear": [],
            "evidence": [{"field": "selection", "source": [0, len(text)], "text": text}],
        }
    )
    d.focus = row["id"]
    msg = "He actualizado la opción del borrador."
    if row["details"].get("unspecified_days"):
        msg += " Queda concretar qué días quieres incluir."
    return d.result("edit", msg, [row["id"]])


class Assistant38(Assistant17):
    engine_version = 38

    def __init__(self, state, today, analyze):
        super().__init__(state, today, analyze)
        self.dialogue = Dialogue38(lambda text: refine(text, analyze(text)))

    def _start_turn(self, text):
        d = self.dialogue
        d.turn += 1
        d.turns[d.turn] = text
        return d

    def _handle11(self, text, n):
        d = self.dialogue
        if self.route == "draft" and not (self.pending or self.wait or d.waiting):
            if re.match(
                r"^(?:quiero saber|sabes|dime|me puedes decir) (?:que (?:tengo|hay)|si (?:tengo|hay) algo)\b",
                n,
            ):
                return d.result("list", "Este es el borrador actual.")
            if re.match(
                r"^(?:me duele|me molesta|me siento|he tenido dolor|me dolia)\b", n
            ) and not re.search(r"\b(?:tengo que|recuerdame|apunta|anota|debo|necesito)\b", n):
                return self.out(
                    "chat",
                    "Lo tomo como contexto. Si quieres organizar una actividad, indica cuál.",
                )
            if SHOW_ALL.fullmatch(n) or ONLY.fullmatch(n):
                d.task_view = bool(ONLY.fullmatch(n))
                return d.result(
                    "list",
                    "Estas son las actividades del borrador."
                    if d.items
                    else "Todavía no hay propuestas.",
                )
            for resolver in (condition_reply, short_reply, alternative_reply, days_reply):
                result = resolver(self, text, n)
                if result is not None:
                    return result
            # A leading time plus a new appointment is not a request to
            # reschedule whichever previous draft happened to have focus.
            if re.match(r"^a las? ", n) and d.active() and parse(text):
                self._start_turn(text)
                return d.add_dictation(text, n)
        return super()._handle11(text, n)

    def handle(self, text):
        was_active = getattr(self, "_support28", False)
        result = super().handle(text)
        self._resumed38 = was_active and not getattr(self, "_support28", False)
        if result.get("kind") == "add" and any(
            r["details"].get("completed_occurrence") for r in result["items"]
        ):
            result["completed_dates"] = {
                str(x["id"]): x["resolved_date"]
                for x in self.resolved_dates()
                if x["resolved_date"]
                and self.dialogue.items[x["id"]]["details"].get("completed_occurrence")
            }
        if self.dialogue.task_view:
            result["task_view"] = True
            if "items" in result:
                result["items"] = [row for row in result["items"] if row["status"] != "habit"]
        return result

    def resolved_dates(self):
        rows = super().resolved_dates()
        for row in rows:
            vals = row["date_text"]
            if not row["origin_date"] or len(vals) != 1 or row["resolution"] != "review":
                continue
            val = re.sub(r"^(?:para )?(?:el )?(?:proximo )?", "", clean(vals[0]))
            if val not in DAYS:
                continue
            q = self.dialogue.items[row["id"]]
            anchor = date.fromisoformat(row["origin_date"])
            delta = (DAYS.index(val) - anchor.weekday()) % 7
            done = q.get("details", {}).get("completed_occurrence", {}).get("text", "")
            if not delta and ("hoy" in norm(done) or "proximo" in norm(vals[0])):
                delta = 7
            elif not delta:
                continue
            actual = anchor + timedelta(days=delta)
            row.update(
                resolved_date=actual.isoformat(),
                resolution="past" if actual < self.today else "resolved",
            )
        return rows


def days_reply(a, text, n):
    d = a.dialogue
    rows = [r for r in d.active({"pending"}) if r["details"].get("unspecified_days")]
    if not rows:
        return None
    if re.search(r'[?¿"«»]', text):
        return None
    mo = re.fullmatch(
        r"(?:(?:el resto|los demas dias|los otros dias)(?: son| serian)?[, ]+)?(?:solo )?(?:los )?((?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)(?:(?:, ?| y |,? )(?:los )?(?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?))*)",
        n,
    )
    if not mo:
        return None
    if len(rows) != 1 or d.focus != rows[0]["id"] or rows[0]["details"].get("alternatives"):
        return a.out("clarify", "Elige primero la actividad y después indica los días.")
    row = rows[0]
    vals = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"]
    days = [vals[i] for i, key in enumerate(DAYS) if re.search(r"\b" + key + r"s?\b", mo[1])]
    if not days:
        return None
    d = a._start17(text)
    fields = {"days": days, "repeat": ["cada semana"]}
    row["fields"].update(fields)
    row["details"].pop("unspecified_days")
    if not row["details"]:
        row.update(status="draft", state="firm")
    row["last_turn"] = d.turn
    row["changes"].append(
        {
            "turn": d.turn,
            "fields": deepcopy(fields),
            "clear": [],
            "evidence": [{"field": "days", "source": [0, len(text)], "text": text}],
        }
    )
    d.focus = row["id"]
    return d.result("edit", "He ajustado los días del borrador.", [row["id"]])


# Scoped acknowledgements for real preconditions. A reply is accepted only
# when its subject and polarity match exactly one existing condition.
RECEIVED = re.compile(
    r"ya (?:tengo|recibi|he recibido|me llegaron|me han llegado|me mandaron|me han mandado|me enviaron|me han enviado) (.+)"
)
EXPECTED = re.compile(
    r"(?:si|cuando|en cuanto|una vez que) (?:tenga|reciba|me lleguen|me manden|me envien|me llegue) (.+)"
)
WEATHER = {
    "ya no llueve": {"si no llueve", "si escampa", "cuando escampe", "en cuanto escampe"},
    "ya ha dejado de llover": {"si no llueve", "si escampa", "cuando escampe", "en cuanto escampe"},
    "ya ha escampado": {"si no llueve", "si escampa", "cuando escampe", "en cuanto escampe"},
    "ya escampo": {"si no llueve", "si escampa", "cuando escampe", "en cuanto escampe"},
}


def condition_reply(a, text, n):
    if re.search(r'[?¿"«»]', text) or len(text) > 120:
        return None
    got = RECEIVED.fullmatch(n)
    if not got and n not in WEATHER:
        return None
    rows = []
    for q in a.dialogue.active({"pending"}):
        c = q["details"].get("condition")
        if not isinstance(c, str):
            continue
        c = clean(c)
        expected = EXPECTED.fullmatch(c)
        if c in WEATHER.get(n, set()) or (expected and got and got[1] == expected[1]):
            rows.append(q)
    if not rows:
        return None
    if len(rows) > 1:
        return a.out(
            "clarify", "Esa condición aparece en varias propuestas. Dime cuál quieres revisar."
        )
    row = rows[0]
    d = a._start17(text)
    condition = row["details"].pop("condition")
    row["last_turn"] = d.turn
    # Meeting a condition is independent from accepting a tentative time.
    row["state"] = "possible"
    row["changes"].append(
        {
            "turn": d.turn,
            "fields": {},
            "clear": [],
            "previous_condition": condition,
            "evidence": [{"field": "condition_met", "source": [0, len(text)], "text": text}],
        }
    )
    d.focus = row["id"]
    return d.result(
        "edit",
        "La condición se ha cumplido. La actividad sigue pendiente de tu decisión.",
        [row["id"]],
    )
