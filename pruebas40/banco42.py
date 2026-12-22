"""Casos combinatorios. Miden cobertura específica, no precisión en usuarios reales."""

from collections import Counter
from itertools import product
from multiprocessing import get_context
from tempfile import TemporaryDirectory
import sys
import unicodedata
from consola import Session

ENTRADAS = [
    "A ver, ",
    "Oye, ",
    "Porfa, ",
    "Mira, ",
    "Bro, ",
    "Bueno, pues ",
    "En principio, ",
    "A ver hijo, ",
    "Si eres tan amable, ",
    "Hola, una cosilla, ",
]
EQUIVALENCIAS = [
    ("ponerme con mates", "estudiar matemáticas"),
    ("darle al tfg", "trabajar en el TFG"),
    ("hacer unos largos", "nadar"),
    ("darle al hierro", "entrenar con pesas"),
    ("echarles un agua a los tiestos", "regar las macetas"),
    ("darle un meneo al cuarto", "ordenar el cuarto"),
    ("pasarme por la botica", "ir a la farmacia"),
    ("sacar al perrete", "pasear al perro"),
    ("pillar pan", "comprar pan"),
    ("hacer llegar la documentación", "enviar la documentación"),
    ("proceder a la revisión del informe", "revisar el informe"),
    ("ponerle de comer al michi", "dar de comer al gato"),
]
HORAS = ["09:35", "11:20", "15:10", "17:15", "21:40"]
CASOS = ["directa", "duda", "exclusión", "dos horas", "condición"]


def iniciar():
    global db
    db = TemporaryDirectory()


def normalizar(s):
    return "".join(
        x for x in unicodedata.normalize("NFD", s.lower()) if not unicodedata.combining(x)
    )


def comprobar(params):
    saludo, (frase, sentido), hora, caso = params
    otra = f"{int(hora[:2]) + 1:02d}{hora[2:]}"
    final = {
        "duda": ", pero no lo des por hecho",
        "exclusión": ", pero no me apuntes eso",
        "dos horas": f" o a las {otra}, aún no lo sé",
    }.get(caso, "")
    condición = "si escampa, " if caso == "condición" else ""
    texto = f"{saludo}{condición}mañana tengo que {frase} a las {hora}{final}."
    s = Session(db.name, day="2026-12-22")
    result = s.send(texto)
    assert result["simulation_only"] and not result["can_apply"]
    cards = [r for r in result["drafts"] if r["status"] not in ("context", "cancelled")]
    if caso == "exclusión":
        ok = not cards and not result.get("expression_prompt")
    elif len(cards) != 1:
        ok = False
    else:
        card = cards[0]
        fields = card["fields"]
        info = card["details"]
        ok = (
            normalizar(sentido) in normalizar(card["title"] + " " + result["result"]["answer"])
            and [normalizar(x) for x in fields.get("date", [])] == ["manana"]
            and card["status"] == ("draft" if caso == "directa" else "pending")
        )
        if caso == "dos horas":
            ok = ok and not fields.get("time") and info.get("clock_choices") == [hora, otra]
        else:
            ok = ok and fields.get("time") == [hora]
        if caso == "condición":
            ok = ok and "escampa" in normalizar(info.get("condition", ""))
    if not ok and "--fallos" in sys.argv:
        print(
            "Fallo",
            caso,
            texto,
            str([(c["title"], c["status"], c["fields"], c["details"]) for c in cards])[:230],
            flush=True,
        )
    return caso, ok


if __name__ == "__main__":
    casos = list(product(ENTRADAS, EQUIVALENCIAS, HORAS, CASOS))
    total = Counter()
    bien = Counter()
    with get_context("spawn").Pool(4, initializer=iniciar) as workers:
        for caso, ok in workers.imap_unordered(comprobar, casos, chunksize=20):
            total[caso] += 1
            bien[caso] += int(ok)
    for k in CASOS:
        print(k, bien[k], "/", total[k])
    print("Total", sum(bien.values()), "/", len(casos))
    sys.exit(0 if sum(bien.values()) == len(casos) else 1)
