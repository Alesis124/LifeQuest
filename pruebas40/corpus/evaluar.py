"""Criterio binario por conversación, independiente de la red, orden libre, campos estrictos."""

from collections import Counter
import json, re, sys, unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parent


def leer(path):
    with open(path, encoding="utf8") as f:
        return {x["id"]: x for x in map(json.loads, f)}


def norm(s):
    s = unicodedata.normalize("NFD", str(s).lower().replace("ñ", "ŋ"))
    return " ".join(
        re.findall(r"\w+", "".join(c for c in s if not unicodedata.combining(c)))
    ).replace("ŋ", "ñ")


def dia(s):
    return re.sub("^(?:para |el )+", "", norm(s))


def frecuencia(s):
    v = norm(s)
    if v in ("diariamente", "todos los dias", "cada dia", "a diario"):
        return "diaria"
    return (
        re.sub("^(?:los |cada |el |todos los )+", "", v)
        .replace("sabados", "sabado")
        .replace("domingos", "domingo")
    )


def condicion(s):
    return re.sub(r"^(?:(?:pero|solo|unicamente) )+", "", norm(s))


def fallos(turno, out):
    expected = turno["esperado"]
    live = out["tarjetas"][:]
    errors = set()
    if not out.get("modo_simulacion"):
        errors.add("simulación")
    if not out.get("respuesta") or out["tipo"] == "support":
        errors.add("respuesta")
    if len(live) < len(expected):
        errors.add("faltan tarjetas")
    if len(live) > len(expected):
        errors.add("sobran tarjetas")
    for gold in expected:
        match = next(
            (
                x
                for x in live
                if norm(x["title"].split(" · ")[0]) == norm(gold["accion"])
            ),
            None,
        )
        if match is None:
            errors.add("acción ausente o título distinto")
            continue
        live.remove(match)
        f = match["fields"]
        d = match["details"]
        if match["status"] != ("pending" if gold["estado"] == "pendiente" else "draft"):
            errors.add("estado")
        if (
            f.get("time", []) != ([gold["hora"]] if gold["hora"] else [])
            or f.get("time_window")
            or f.get("end_time")
        ):
            errors.add("hora")
        if sorted(d.get("clock_choices", [])) != sorted(gold.get("opciones", [])):
            errors.add("opciones")
        if gold.get("opciones") and not all(
            s in out["respuesta"] for s in gold["opciones"]
        ):
            errors.add("pregunta horaria")
        if [dia(v) for v in f.get("date", [])] != (
            [dia(gold["fecha"])] if gold.get("fecha") else []
        ):
            errors.add("fecha")
        if f.get("duration", []) != ([gold["minutos"]] if "minutos" in gold else []):
            errors.add("duración")
        freq = frecuencia(gold.get("repeticion", ""))
        reps = [frecuencia(s) for s in f.get("repeat", [])]
        days = [frecuencia(s) for s in f.get("days", [])]
        if freq == "diaria":
            if reps != ["diaria"] or days:
                errors.add("repetición")
        elif freq:
            if not (
                reps in (["semana"], ["semanalmente"], ["semanal"], [freq])
                and days == [freq]
            ):
                errors.add("repetición")
        elif reps or days:
            errors.add("repetición")
        if condicion(d.get("condition", "")) != condicion(gold.get("condicion", "")):
            errors.add("condición")
        if (
            d.get("alternatives")
            or d.get("suggested_time")
            or (
                not gold.get("opciones")
                and any(
                    d.get(k)
                    for k in (
                        "schedule_unresolved",
                        "tentative_schedule",
                        "tentative_date",
                    )
                )
            )
        ):
            errors.add("incertidumbre añadida")
    return sorted(errors)


def calificar(row, result):
    if "error" in result or len(row["turnos"]) != len(result["turnos"]):
        return ["error de ejecución"]
    return sorted(
        set(e for t, o in zip(row["turnos"], result["turnos"]) for e in fallos(t, o))
    )


def resumen(rs):
    data = leer(ROOT / "casos.jsonl")
    scores = {i: calificar(data[i], v) for i, v in rs.items()}
    for key in ("tipo", "registro"):
        for label in dict.fromkeys(d[key] for d in data.values()):
            found = [e for i, e in scores.items() if data[i][key] == label]
            print(
                label,
                len(found) - sum(map(bool, found)),
                "/",
                len(found),
                Counter(e for x in found for e in x).most_common(3)
                if key == "tipo"
                else "",
            )
    print(
        "Total",
        sum(not x for x in scores.values()),
        "/",
        len(scores),
        Counter(e for x in scores.values() for e in x),
    )


if __name__ == "__main__":
    rs = {}
    for arg in sys.argv[1:]:
        rs.update(leer(arg))
    resumen(rs)
