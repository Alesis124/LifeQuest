"""One projection for the chat and the 0.7 application. Never stores a task."""

import re
from copy import deepcopy

from conversation26 import schedule, title
from conversation28 import conflicts
from conversation37 import cards as prior_cards
from conversation37 import render as prior_render
from text_features import norm


def cards(rows, task_view=False):
    if task_view:
        rows = [r for r in rows if r["status"] != "habit"]
    result = prior_cards(rows)
    for r in result:
        if r["status"] in ("context", "cancelled"):
            continue
        d = r["details"]
        if d.get("unspecified_days"):
            r["title"] += " · los demás días (por concretar)"
        if d.get("no_fixed_date"):
            r["title"] += " · sin fecha fija"
        f = r["fields"]
        if (
            f.get("time")
            and f.get("period")
            and all(
                norm(part)
                in (
                    "por la manana",
                    "por la tarde",
                    "por la noche",
                    "a mediodia",
                    "a la hora de comer",
                )
                for part in f["period"]
            )
        ):
            f.pop("period", None)
    return result


def activity(r):
    d = r["details"]
    if d.get("alternatives"):
        options = [title({"title": v["text"]}) for v in d["alternatives"]]
        return " o ".join(v if i == 0 else v[:1].lower() + v[1:] for i, v in enumerate(options))
    name = title(r)
    if d.get("alternative_object"):
        name += " o " + d["alternative_object"]["text"]
    if norm(name) == "comprar algo de tal":
        return "Compra por concretar"
    return name


def nice(r):
    row = deepcopy(r)
    d = row["details"]
    f = row["fields"]
    d.pop("alternative_object", None)
    if f.get("period") == f.get("repeat"):
        f.pop("period", None)
    if d.get("clock_choices"):
        d.pop("tentative_schedule", None)
        d.pop("suggested_time", None)
    t = schedule(row)
    if d.get("clock_choices"):
        t = " · ".join(x for x in (t, " o ".join(d["clock_choices"]) + " (por confirmar)") if x)
    if d.get("unspecified_days"):
        t = "los demás días (por concretar)" + (" · " + t if t else "")
    if d.get("no_fixed_date"):
        t = " · ".join(x for x in (t, "sin fecha fija") if x)
    t = t.replace("(posiblemente compartidos)", "en conjunto (por confirmar)")
    t = re.sub("cada mañana / todos los días", "cada mañana", t, flags=re.I)
    t = re.sub("los lunes miércoles y viernes", "los lunes, miércoles y viernes", t, flags=re.I)
    t = re.sub("^Por la ", "por la ", t)
    t = t.replace(" · Por la ", " · por la ")
    return "- " + activity(r) + (" · " + t if t else "")


def sections(rows):
    out = []
    for status, heading in [
        ("draft", "Propuestas"),
        ("confirmed", "Aceptadas en el borrador"),
        ("pending", "Por decidir"),
        ("habit", "Hábitos"),
    ]:
        group = [q for q in rows if q["status"] == status]
        if group:
            out.append(heading + "\n" + "\n".join(nice(q) for q in group))
    return out


def render(result, text=""):
    kind = result.get("kind")
    if kind == "support":
        return result["message"]
    rows = result.get("items", [])
    active = [r for r in rows if r["status"] not in ("context", "cancelled")]
    if kind == "list":
        return "\n\n".join(sections(active)) or "No hay actividades visibles en el borrador."
    if kind == "edit" and any(
        r["details"].get("unspecified_days") for r in active if r["id"] in result.get("changed", [])
    ):
        return (
            result["message"]
            + "\n"
            + "\n".join(nice(r) for r in active if r["id"] in result["changed"])
        )
    if kind != "add":
        return prior_render(result, text)
    ids = set(result.get("changed", []))
    group = [r for r in active if r["id"] in ids]
    if not group:
        return prior_render(result, text)
    short = [r for r in group if r["details"].get("short_clock")]
    p = result.get("analysis") or {}
    if len(group) == len(short) == 1:
        row = short[0]
        possibilities = " o a las ".join(row["details"]["clock_choices"])
        when = " ".join(
            row["fields"].get("date", [])
            or row["fields"].get("days", [])
            or row["fields"].get("repeat", [])
        )
        label = "«" + activity(row) + "»" + (" " + when.lower() if when else "")
        condition = row["details"].get("condition", "")
        prefix = ("Lo dejo pendiente de que se cumpla «" + condition + "». ") if condition else ""
        return prefix + f"Para {label}, ¿te refieres a las {possibilities}?"
    if result.get("task_view") or short or all(r["status"] == "pending" for r in group):
        out = sections(group)
        if p.get("excluded"):
            out.append(
                "He dejado fuera " + ", ".join(title(q).lower() for q in p["excluded"]) + "."
            )
        if short:
            out.append(
                "Indica el nombre de cada actividad pendiente y su hora en formato de 24 horas."
            )
        if result.get("task_view") and any(r["details"].get("alternatives") for r in group):
            out.append("Para elegir una opción, escribe «Elijo» y el nombre de la actividad.")
        if not result.get("task_view") and not short:
            if re.search(
                r"\b(?:no se|no tengo claro)\b[^.!?]{0,40}\bque parte me toca\b", norm(text)
            ):
                out.append(
                    "Si te sirve, puedes empezar por preguntar qué parte del trabajo te toca. Lo dejo sin confirmar."
                )
        pairs = [(a, b) for a, b in conflicts(active) if a["id"] in ids or b["id"] in ids]
        if pairs:
            a, b = pairs[0]
            out.append(f"«{title(a)}» y «{title(b)}» podrían solaparse si coinciden el mismo día.")
        return "\n\n".join(out)
    if (
        len(group) == 1
        and group[0]["status"] == "draft"
        and not p.get("excluded")
        and not group[0].get("details")
        and len(ids) == 1
    ):
        return "Propuesta\n" + nice(group[0])
    answer = prior_render(result, text)
    answer = answer.replace("los lunes miércoles y viernes", "los lunes, miércoles y viernes")
    answer = answer.replace(" · 120 min", " · 2 h")
    for r in group:
        iso = result.get("completed_dates", {}).get(str(r["id"]))
        dates = r["fields"].get("date", [])
        if iso and len(dates) == 1:
            line = "- " + title(r) + " · " + dates[0]
            answer = answer.replace(line, line + " (" + iso[8:10] + "/" + iso[5:7] + ")", 1)
    return answer
