"""Small, reversible edits for LifeQuest's local Android dialogue."""

import re

from assistant10 import clean
from assistant17 import minutes
from assistant38 import WEATHER
from conversation26 import title
from conversation38 import nice
from dialogue8 import RISK
from discourse_dev import evidence
from guards20 import reason as guard
from planning40 import Assistant40
from spanish41 import DATE, HH
from spanish41 import analyze as improve

AMOUNT = (
    r"(?:un cuarto de hora|tres cuartos de hora|media hora|un par de horas|"
    r"(?:una|dos) horas? y media|(?:[0-9]{1,3}|un|una|dos|tres|cuatro|cinco|diez|quince|veinte|treinta|cuarenta|cuarenta y cinco) (?:min(?:uto)?s?|horas?))"
)
SHIFT = re.compile(
    r"(?:(?:mejor|pues|vale|oye|bueno|entonces|ahora|por favor)[, ]+)*"
    r"(?:(?P<cmd>retras(?:a|ala|alo)|adelant(?:a|ala|alo)|mueve(?:la|lo)?|ponl[oa]|pasal[oa]|aplaza(?:la|lo)?) )?"
    r"(?:(?P<which>#\d{1,4}|(?:la |el )?(?:primer[ao]|segund[ao]|tercer[ao]|ultim[ao])(?: tarea)?|(?:la|el|lo) de(?:l)? [a-z ]{2,42})[, ]+)?"
    r"(?P<amount>" + AMOUNT + r")"
    r"(?: (?P<dir>mas tarde|mas temprano|antes|despues|mas pronto))?(?:,? por favor)?"
)
ORDINAL = re.compile(
    r"(?:(?:vale|mejor|pues|al final|prefiero|elijo|quiero|me quedo con)[, ]+)*(?:la |lo |el )?(primer[ao]|segund[ao])(?: opcion| alternativa| hora)?"
)
TRIGGER = re.compile(
    r"(?:si|cuando|en cuanto|una vez que|tan pronto como) (?:tenga|reciba|tengo|recibo|me (?:pasan|pasen|llegan?|lleguen?|llegue|manda[n]?|mande[n]?|envia[n]?|envie[n]?|entregan?|entreguen?)) (.{1,60})"
)
ARRIVAL = re.compile(
    r"(?:ya |por fin )?(?:tengo|recibi|he recibido|me (?:llego|llegaron|ha llegado|han llegado|mandaron|han mandado|han pasado|pasaron|han enviado|enviaron|han entregado)) (.{1,60})"
)
SCHEDULE = re.compile(
    r"(?:, ?| y | )(?:(?:ponl[oa]|apuntal[oa]|programal[oa]|dejalo|agendalo)(?: para)? |para )(?P<date>"
    + DATE
    + r") a las? (?P<time>"
    + HH
    + r")"
)
WEATHER41 = {**WEATHER}
for phrase in (
    "ya no llueve",
    "ya ha escampado",
    "ya ha dejado de llover",
    "ya escampo",
    "ha escampado",
    "ya dejo de llover",
):
    WEATHER41[phrase] = WEATHER["ya no llueve"] | {
        "si deja de llover",
        "si ha dejado de llover",
        "cuando deje de llover",
    }
ORDERS = {"primer": 0, "segund": 1, "tercer": 2, "ultim": -1}


def move_time(a, text, n):
    m = SHIFT.fullmatch(n)
    if not m:
        return
    cmd = m["cmd"] or ""
    sign = -1 if cmd.startswith("adelant") else 1 if cmd.startswith(("retras", "aplaza")) else None
    if not (sign or m["dir"]):
        return
    if m["dir"]:
        direction = -1 if m["dir"] in ("antes", "mas temprano", "mas pronto") else 1
        if sign and direction != sign:
            return a.out("clarify", "¿Quieres adelantar la hora o retrasarla?")
        sign = direction
    amount = (
        re.sub(r" mins?$", " minutos", m["amount"])
        .replace("cuarenta y cinco", "45")
        .replace("cuarenta", "40")
    )
    shift = minutes(amount)
    d = a.dialogue
    pool = d.active({"draft", "pending", "confirmed", "habit"})
    if not pool:
        return a.out("clarify", "Dime primero qué actividad quieres mover y a qué hora estaba.")
    which = m["which"]
    row = None
    if which:
        order = re.fullmatch(r"(?:la |el )?(primer|segund|tercer|ultim)[ao](?: tarea)?", which)
        if order:
            idx = ORDERS[order[1]]
            if idx < len(pool):
                row = pool[idx]
        elif which.startswith("#"):
            row = next((x for x in pool if x["id"] == int(which[1:])), None)
        elif not re.search(r"\b(?:no|ni|pero|si|excepto|salvo|y|o|sin)\b", which):
            row = a._named17(which, pool)
    elif len(pool) == 1:
        row = pool[0]
    elif d.focus is not None:
        row = next((x for x in pool if d.focus == x["id"]), None)
    if not row:
        return a.out(
            "clarify",
            "¿Cuál quieres mover? Puedes decir «la segunda media hora más tarde» o usar su número.",
        )
    f = row["fields"]
    if (
        not shift
        or row["status"] not in ("draft", "confirmed")
        or row["state"] != "firm"
        or row.get("details")
        or len(f.get("time", [])) != 1
        or len(f.get("end_time", [])) > 1
        or f.get("time_window")
    ):
        return a.out(
            "clarify",
            "Necesito una única hora de inicio para mover esa actividad. El borrador sigue igual.",
        )
    fields = {}
    for k in ("time", "end_time"):
        if not f.get(k):
            continue
        v = str(f[k][0])
        if not re.fullmatch(HH, v):
            return a.out("clarify", "Indica una hora en formato de 24 horas.")
        h, mi = map(int, v.split(":"))
        total = h * 60 + mi + sign * shift
        if not 0 <= total < 1440 or (
            k == "time"
            and len(f.get("duration", [])) == 1
            and (not str(f["duration"][0]).isdigit() or total + int(f["duration"][0]) > 1440)
        ):
            return a.out(
                "clarify", "El cambio cruzaría la medianoche. ¿Qué día y qué hora quieres?"
            )
        fields[k] = [f"{total // 60:02d}:{total % 60:02d}"]
    d = a._start17(text)
    a._update17(row, fields, d.turn, text)
    row["changes"][-1]["evidence"] = [evidence(text, 0, len(text), k) for k in fields]
    d.focus = row["id"]
    return d.result("edit", "He movido el horario del borrador.", [row["id"]])


def activate_clock(row):
    d = row["details"]
    if not d.get("alternatives") and d.get("schedule_unresolved") and not d.get("short_clock"):
        values = (d.get("tentative_schedule") or {}).get("time", [])
        if len(values) == 2 and not row["fields"].get("time") and not d.get("condition"):
            d.update(short_clock=True, clock_choices=values)


def choose(a, text, n):
    m = ORDINAL.fullmatch(n)
    if not m:
        return
    pool = [
        r
        for r in a.dialogue.active({"pending", "habit"})
        if r["details"].get("alternatives") or r["details"].get("clock_choices")
    ]
    if len(pool) > 1:
        return a.out(
            "clarify",
            "Hay varias decisiones pendientes. Dime el nombre de la opción que prefieres.",
        )
    if not pool:
        return
    row = pool[0]
    idx = int(m[1].startswith("segund"))
    opts = row["details"].get("alternatives")
    if not opts:
        times = row["details"].get("clock_choices", [])
        if (
            len(times) != 2
            or len(a.dialogue.active({"draft", "pending", "confirmed", "habit"})) > 1
            and row["id"] != a.dialogue.focus
        ):
            return a.out("clarify", "Indica el nombre de la actividad y la hora completa.")
        d = a._start17(text)
        for k in ("clock_choices", "tentative_schedule", "short_clock", "schedule_unresolved"):
            row["details"].pop(k, None)
        conditional = bool(row["details"].get("condition"))
        more = bool(row["details"]) or len(row["fields"].get("date", [])) > 1
        row.update(
            status="pending" if more else "draft",
            state="conditional" if conditional else "possible" if more else "firm",
        )
        a._update17(row, {"time": [times[idx]]}, d.turn, text)
        row["changes"][-1]["evidence"] = [evidence(text, 0, len(text), "time")]
        d.focus = row["id"]
        return d.result("edit", "He actualizado la hora en el mismo borrador.", [row["id"]])
    if len(opts) != 2 or "hora" in n or row["details"].get("clock_choices"):
        return a.out("clarify", "Dime qué actividad eliges por su nombre.")
    label = title({"title": opts[idx]["text"]})
    d = a._start17(text)
    row["title"] = label
    row["details"].pop("alternatives")
    activate_clock(row)
    more = bool(row["details"] or len(row["fields"].get("date", [])) > 1)
    row.update(
        status="pending" if more else "draft",
        state="conditional" if row["details"].get("condition") else "possible" if more else "firm",
    )
    a._update17(row, {}, d.turn, text)
    row["changes"][-1]["evidence"] = [evidence(text, 0, len(text), "selection")]
    d.focus = row["id"]
    return d.result("edit", "He actualizado la opción del borrador.", [row["id"]])


def acknowledge(a, text, n):
    # Acknowledging a prerequisite cannot by itself approve the activity.
    plan = SCHEDULE.search(n)
    if plan and plan.end() != len(n):
        return
    first = n[: plan.start()] if plan else n
    got = ARRIVAL.fullmatch(first)
    weather = WEATHER41.get(first, set())
    if not (got or weather):
        return
    matches = []
    for row in a.dialogue.active({"pending"}):
        cond = row["details"].get("condition")
        if not isinstance(cond, str):
            continue
        cond = clean(cond)
        expected = TRIGGER.fullmatch(cond)
        if cond in weather or (expected and got and got[1] == expected[1]):
            matches.append(row)
    if not matches:
        return
    if len(matches) > 1:
        return a.out("clarify", "Hay varias actividades con esa condición. ¿A cuál te refieres?")
    row = matches[0]
    if plan and (
        row["fields"].get("days")
        or row["fields"].get("end_time")
        or row["fields"].get("repeat")
        or row["details"].get("alternatives")
        or row["details"].get("clock_choices")
    ):
        return a.out(
            "clarify",
            "Hay más de una decisión pendiente. Indica primero la actividad y el horario.",
        )
    d = a._start17(text)
    details = row["details"]
    cond = details.pop("condition")
    fields = {}
    if plan:
        fields = {
            "date": [text.strip()[slice(*plan.span("date"))].lower()],
            "time": [plan["time"].zfill(5)],
        }
        for k in (
            "no_fixed_date",
            "tentative_period",
            "tentative_date",
            "schedule_unresolved",
            "tentative_schedule",
            "suggested_time",
        ):
            details.pop(k, None)
        if details.get("activity_link", {}).get("kind") == "shared_condition":
            details.pop("activity_link")
            details.pop("linked_sources", None)
    a._update17(row, fields, d.turn, text)
    row["changes"][-1].update(
        previous_condition=cond,
        evidence=[evidence(text, 0, len(text), "condition_met")]
        + [
            evidence(
                text,
                plan.start(k) + len(text) - len(text.lstrip()),
                plan.end(k) + len(text) - len(text.lstrip()),
                k,
            )
            for k in fields
        ],
    )
    d.focus = row["id"]
    firm = bool(plan and not details)
    row.update(state="firm" if firm else "possible", status="draft" if firm else "pending")
    msg = (
        "He ajustado la propuesta."
        if firm
        else "Ya se cumple la condición. La actividad sigue pendiente de tu decisión."
    )
    return d.result("edit", msg, [row["id"]])


def resolve_day(a, text, n):
    if not re.fullmatch(
        r"(?:(?:mejor|vale|pues)[, ]+)?(?:(?:ponl[oa]|dejalo|programal[oa]|agendalo)(?: para)? |para )?"
        + DATE
        + r"(?: a las? "
        + HH
        + r")?",
        n,
    ):
        return
    d = a.dialogue
    row = next((x for x in d.active({"pending"}) if x["id"] == d.focus), None)
    if (
        not row
        or set(row["details"]) - {"no_fixed_date"}
        or not (row["details"].get("no_fixed_date") or len(row["fields"].get("date", [])) > 1)
    ):
        return
    day = re.search(r"\b" + DATE + r"\b", n)
    raw = text.strip()
    fields = {"date": [raw[slice(*day.span())].lower()]}
    clock = re.search(HH, n)
    if clock:
        fields["time"] = [clock[0].zfill(5)]
    d = a._start17(text)
    row["details"].pop("no_fixed_date", None)
    row.update(status="draft", state="firm")
    a._update17(row, fields, d.turn, text)
    row["changes"][-1]["evidence"] = [evidence(text, 0, len(text), k) for k in fields]
    return d.result("edit", "He concretado la fecha de la propuesta.", [row["id"]])


class Assistant41(Assistant40):
    engine_version = 41

    def __init__(self, state, today, analyze):
        super().__init__(state, today, analyze)
        previous = self.dialogue.analyze
        self.dialogue.analyze = lambda t: improve(t, previous)

    def _handle11(self, text, n):
        if (
            self.route == "draft"
            and not (self.pending or self.wait or self.dialogue.waiting)
            and len(n) <= 160
            and not re.search(RISK, n)
            and not re.search(r'[?¿"«»“”]', text)
            and not guard(text, False)
        ):
            pending = [
                r
                for r in self.dialogue.active({"pending"})
                if r["details"].get("clock_choices") or r["details"].get("alternatives")
            ]
            if pending and re.fullmatch(
                r"(?:no,? )?(?:ninguna|ninguna de las dos|ninguna de ellas)", n
            ):
                if len(pending) > 1:
                    return self.out("clarify", "¿Qué propuesta quieres descartar? Dime su número.")
                d = self._start_turn(text)
                return d.apply("cancel", [pending[0]["id"]])
            for resolver in (move_time, choose, acknowledge, resolve_day):
                result = resolver(self, text, n)
                if result is not None:
                    return result
        result = super()._handle11(text, n)
        if result.get("kind") == "edit":
            for key in result.get("changed", []):
                row = self.dialogue.items.get(key)
                if row:
                    activate_clock(row)
        return result


def human_reply(result, text):
    if result.get("kind") == "no_tasks" and (result.get("analysis") or {}).get("veto41"):
        result["answer"] = "De acuerdo, dejo ese mensaje fuera del borrador."
        return
    if result.get("kind") not in ("add", "edit"):
        return
    changed = set(result.get("changed", []))
    group = [
        r
        for r in result.get("items", [])
        if r["id"] in changed and r["status"] not in ("context", "cancelled")
    ]
    if not group:
        return
    if result["kind"] == "edit":
        row = group[0]
        if len(group) == 1 and (
            result.get("message") == "He actualizado la opción del borrador."
            or SHIFT.fullmatch(clean(text))
            or ORDINAL.fullmatch(clean(text))
            or (row["changes"] and row["changes"][-1].get("previous_condition"))
        ):
            result["answer"] = result["message"] + "\n" + nice(row)
            if row["details"].get("clock_choices"):
                result["answer"] += "\n¿Qué hora prefieres?"
            elif len(row["fields"].get("date", [])) > 1:
                result["answer"] += "\n¿Para qué día lo dejamos?"
        return
    if not all(r["status"] == "pending" for r in group) or any(
        r["details"].get("short_clock") for r in group
    ):
        return
    answer = result["answer"]
    if not answer.startswith("Por decidir\n"):
        return
    intro = (
        "Lo dejo como posibilidad."
        if len(group) == 1
        else "Dejo estas ideas pendientes hasta que decidas."
    )
    answer = intro + answer[len("Por decidir") :]
    next_step = ""
    for r in group:
        condition = clean(str(r["details"].get("condition", "")))
        pending = TRIGGER.fullmatch(condition)
        if pending and len(pending[1]) <= 32:
            item = r["details"]["condition"][-len(pending[1]) :]
            if r["fields"].get("time"):
                next_step = f"Cuando se cumpla la condición, puedes decir «Ya tengo {item}»."
            else:
                next_step = f"Cuando lo tengas claro, puedes decir «Ya tengo {item}, ponlo mañana a las 10:00» para concretar el día y la hora."
            break
        if condition in WEATHER41["ya ha escampado"]:
            next_step = "Cuando deje de llover, puedes decir «Ya ha escampado». La propuesta seguirá pendiente."
            break
    choices = [r for r in group if r["details"].get("alternatives")]
    if not next_step and choices:
        example = choices[0]["details"]["alternatives"][0]["text"]
        if len(choices) == 1:
            next_step = "Puedes elegir con «la primera» o «la segunda»."
        elif len(example) <= 54:
            next_step = f"Si te decides, puedes decir «Elijo {example}»."
    if next_step:
        answer = answer.split("\n\nSi te sirve, puedes empezar por")[0]
        answer = answer.split("\n\nPara elegir una opción")[0]
        answer += "\n\n" + next_step
    result["answer"] = answer
