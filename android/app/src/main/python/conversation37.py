"""Keep the mobile cards and the Spanish reply consistent, without modifying dialogue state."""

from copy import deepcopy
from conversation26 import title
from conversation36 import render as previous, tasks_only
from text_features import norm


def cards(rows):
    # The 0.7 client displays title/fields and only a few of the details.
    # Preserve the original information in the result and in the dialogue.
    result = deepcopy(list(rows))
    for row in result:
        d = row.get("details", {})
        f = row.get("fields", {})
        if row.get("status") in ("context", "cancelled"):
            continue
        name = title(row)
        if d.get("alternatives"):
            names = [title({"title": v["text"]}) for v in d["alternatives"]]
            name = " o ".join(v if i == 0 else v[:1].lower() + v[1:] for i, v in enumerate(names))
        if d.get("alternative_object"):
            name += " o " + d["alternative_object"]["text"]
        if norm(name) == "comprar algo de tal":
            name = "Compra por concretar"
        if d.get("clock_choices"):
            name += " · " + " o ".join(d["clock_choices"])
            if d.get("suggested_time"):
                d.pop("schedule_unresolved", None)
        elif d.get("suggested_time"):
            name += " · " + d["suggested_time"]
            f.pop("time", None)
        if d.get("linked_sources") and d.get("sequence_duration"):
            name += " (tiempo conjunto por confirmar)"
        if d.get("completed_occurrence"):
            name += " · " + (
                "la de hoy ya está hecha"
                if "hoy" in norm(d["completed_occurrence"]["text"])
                else d["completed_occurrence"]["text"]
            )
        if d.get("alternative_exit"):
            name += " o terminar antes " + d["alternative_exit"]["condition"]
        if d.get("tentative_period"):
            name += " · " + d["tentative_period"]["text"] + " (posible)"
        if d.get("tentative_date"):
            name += " · quizá " + d["tentative_date"]["text"]
        if d.get("tentative_schedule", {}).get("date"):
            name += " · " + " o ".join(d["tentative_schedule"]["date"]) + " (sin fijar)"
        row["title"] = name
        if f.get("period") == f.get("repeat") and f.get("repeat"):
            f.pop("period", None)
        if (
            f.get("time")
            and f.get("period")
            and all(
                norm(part) in ("de la manana", "de la tarde", "de la noche") for part in f["period"]
            )
        ):
            f.pop("period", None)
        if [norm(x) for x in f.get("repeat", [])] == ["cada manana", "todos los dias"] and [
            norm(x) for x in f.get("period", [])
        ] == ["cada manana"]:
            f["repeat"] = ["cada mañana"]
            f.pop("period", None)
    return result


def render(result, text=""):
    answer = previous(result, text)
    if result.get("kind") != "add":
        return answer
    changed = set(result["changed"])
    recent = [q for q in result["items"] if q["id"] in changed]
    if tasks_only(text) and any(q["status"] == "draft" for q in recent):
        return answer
    answer = answer.replace("(posiblemente compartidos)", "en conjunto (por confirmar)")
    pending = [
        q for q in recent if q["status"] == "pending" and q.get("details", {}).get("clock_choices")
    ]
    for q in pending:
        choices = q["details"]["clock_choices"]
        if len(choices) > 1:
            answer = answer.replace(
                "· por decidir: " + " / ".join(choices),
                "· " + " o ".join(choices) + " (por confirmar)",
            )
    if pending:
        if len(pending) == 1:
            question = "¿Qué hora quieres para «" + title(pending[0]).lower() + "»?"
        elif len(pending) == 2:
            first, second = [title(q).lower() for q in pending]
            question = f"¿A qué hora quieres {first} y a qué hora quieres {second}?"
        else:
            question = "¿Qué hora prefieres para cada actividad pendiente? Indica el nombre y la hora de cada una."
        answer = answer.replace("\n\nNo he guardado", "\n\n" + question + "\n\nNo he guardado", 1)
    return answer
