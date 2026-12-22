"""Prueba las 3.000 expresiones contra el adaptador de conversación de Android."""

from collections import Counter
from multiprocessing import get_context
from tempfile import TemporaryDirectory
import sys
from consola import Session
from frases43 import TAREAS
from language40 import key


def setup():
    global folder
    folder = TemporaryDirectory()


def one(item):
    phrase, target = item
    text = "Mañana quiero " + phrase + " a las 18:00."
    if "--exclusiones" in sys.argv:
        text = "No me apuntes " + phrase + " mañana a las 18:00."
    elif "--dudas" in sys.argv:
        text = text[:-1] + ", pero no lo des por hecho."
    elif "--condiciones" in sys.argv:
        text = "Si escampa, " + text.lower()
    s = Session(folder.name, day="2026-12-22")
    result = s.send(text)
    cards = [
        r
        for r in result.get("drafts", [])
        if r["status"] not in ("context", "cancelled")
    ]
    if "error" in result or result.get("can_apply") is not False:
        return "error", (phrase, result.get("error"))
    if "--exclusiones" in sys.argv:
        if not cards and not result.get("expression_prompt"):
            return "bien", None
        return "exclusión", (phrase, str(cards)[:115])
    if len(cards) != 1:
        return "cantidad", (phrase, [(r["title"], r["status"]) for r in cards])
    row = cards[0]
    info = (
        phrase,
        target,
        row["title"],
        row.get("fields"),
        row.get("status"),
        result.get("expression_prompt"),
        text[slice(*row["source"])],
    )
    if result.get("expression_prompt"):
        return "pregunta", info
    pending = "--dudas" in sys.argv or "--condiciones" in sys.argv
    if row["status"] != ("pending" if pending else "draft"):
        return "estado", info
    if key(row["title"]) != key(target):
        return "actividad", info
    if row["fields"].get("time") != ["18:00"] or list(
        map(key, row["fields"].get("date", []))
    ) != ["mañana"]:
        return "horario", info
    if (
        "--condiciones" in sys.argv
        and "escampa" not in row["details"].get("condition", "").lower()
    ):
        return "condición", info
    if text[slice(*row["source"])].lower() != phrase.lower():
        return "texto", info
    return "bien", None


if __name__ == "__main__":
    stats = Counter()
    with get_context("spawn").Pool(4, initializer=setup) as pool:
        for name, info in pool.imap_unordered(one, TAREAS.items(), chunksize=12):
            stats[name] += 1
            if info and "--fallos" in sys.argv:
                print(name, *info, sep=" | ", flush=True)
    print(dict(stats))
    sys.exit(0 if stats["bien"] == len(TAREAS) == 3000 else 1)
