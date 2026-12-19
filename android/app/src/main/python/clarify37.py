"""Resolve hours in existing spoken drafts, never in the saved catalogue."""

import re
from copy import deepcopy
from text_features import norm

WAKE = r"(?:me (?:suelo )?(?:despierto|levanto)|despertarme|levantarme|despertador|hora de (?:despertarme|levantarme))"
NAME = re.compile(
    r"(?:cambia |mueve |pasa |pon |deja |quiero |prefiero |empiezo a |empezar a )?"
    r"(?:el |la )?(?P<label>#\d+|"
    + WAKE
    + r"|(?:(?:preparar|preparo|cocinar|cocino|poner|pongo|prepara|pon) )?"
    r"(?:(?:la|el) )?(?:comida|mesa|almuerzo|cena|desayuno))\s*[,]?\s*"
    r"(?:es |sera |mejor |para )?"
)
SEP = re.compile(r"\s*(?:[,;.]\s*(?:y\s+)?|\by\s+)")
PROMPT = "Dime una hora concreta para cada actividad. Puedes escribir su nombre o su número y la hora en formato de 24 horas."


def needs_time(q):
    d = q.get("details", {})
    if q["status"] == "context":
        return d.get("preference_status") == "possible_correction" and re.search(
            r"despiert|despert|levant", norm(q["title"])
        )
    if q["status"] == "draft":
        return d.get("suggested_time") and set(q["fields"]) <= {"time", "date", "repeat", "days"}
    return q["status"] == "pending" and d.get("clock_choices")


def resolve_times(a, text):
    d = a.dialogue
    todo = [q for q in d.active() if needs_time(q)]
    if not todo or len(text) > 220 or a.route != "draft" or a.wait or d.waiting or a.pending:
        return None
    from scope37 import clocks, fold_offsets

    n = fold_offsets(text)
    if re.search(r'[¿?«»"“”]', text):
        return None
    times = clocks(n)
    if not times:
        return None
    # Only an accented affirmative is a conversational filler. Preserve "si".
    pos = re.match(r"\s*(?:(?:sí|vale|perfecto|correcto)[, ]+)?", text, re.I).end()
    if not (NAME.match(n[pos:]) or re.match(r"^(?:a las? |\d+:)", n[pos:])):
        return None
    changes = {}
    for i, c in enumerate(times):
        prefix = n[pos : c.start].strip()
        if i:
            sep = SEP.match(prefix + " ")
            if not sep:
                return a.out("clarify", PROMPT) if changes else None
            prefix = prefix[sep.end() :].strip()
        label = NAME.fullmatch(prefix)
        if label:
            key = label["label"].split()[-1]
            if key.startswith("#"):
                choices = [q for q in todo if str(q["id"]) == key[1:]]
            elif re.fullmatch(WAKE, label["label"]):
                choices = [q for q in todo if q["status"] == "context"]
            else:
                choices = [
                    q
                    for q in d.active({"draft", "pending", "confirmed", "habit"})
                    if key in norm(q["title"]).split()
                ]
            if not choices or not any(q in todo for q in choices):
                return a.out("clarify", PROMPT) if changes else None
        elif not prefix and len(times) == 1:
            if len(d.active({"draft", "pending", "confirmed", "habit"})) > 1:
                return a.out("clarify", PROMPT)
            choices = todo
        else:
            return a.out("clarify", PROMPT) if changes else None
        if len(choices) != 1 or choices[0]["id"] in changes:
            return a.out("clarify", PROMPT)
        q = choices[0]
        if (
            (
                0 < c.hour < 12
                and not c.marked
                and not c.part
                and not (q["status"] == "context" and c.value() in q["fields"].get("time", []))
            )
            or (c.part and c.hour > 12 and ("manana" in c.part or "madrugada" in c.part))
            or (c.hour < 6 and "noche" in c.part)
        ):
            return a.out("clarify", PROMPT)
        if any(q["details"].get(k) for k in ("condition", "alternatives", "activity_link")):
            return a.out("clarify", PROMPT)
        changes[q["id"]] = (q, c)
        pos = c.end
    if n[pos:].strip(" ,.;!") not in ("", "por favor", "gracias"):
        return a.out("clarify", PROMPT)
    # All or nothing. One reversible change, retaining each original source.
    d = a._start17(text)
    wake = None
    for q, c in changes.values():
        fields = {"time": [c.value()]}
        q["fields"].update(fields)
        for k in ("suggested_time", "tentative_schedule", "clock_choices", "schedule_unresolved"):
            q["details"].pop(k, None)
        q["last_turn"] = d.turn
        if q["status"] == "context":
            q["details"].pop("preference_status", None)
            wake = c.value()
        else:
            q["status"] = "draft"
            q["state"] = "firm"
        ev = {"field": "time", "source": [c.source, c.end], "text": text[c.source : c.end]}
        q["changes"].append(
            {"turn": d.turn, "fields": deepcopy(fields), "clear": [], "evidence": [ev]}
        )
    d.focus = next(iter(changes)) if len(changes) == 1 and not wake else None
    message = "He actualizado el horario en el borrador."
    if wake:
        message = f"Tendré en cuenta que te despiertas a las {wake}."
        if len(changes) > 1:
            message += " He ajustado el borrador."
    return d.result("edit", message, list(changes))
