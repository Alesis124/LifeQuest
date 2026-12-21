"""3,000 reproducible synthetic conversations through the real mobile adapter.
12 openings x 5 activities x 5 slots x 10 phenomena. A regression suite,
not a representative sample of individual speakers. Model weights stay fixed.
"""

import itertools
import multiprocessing
import sys
import tempfile
from collections import Counter

from consola import Session
from text_features import norm

VOICES = (
    "Oye, ",
    "Buenos días. ",
    "A ver, hijo, ",
    "Mira, bro, ",
    "Le explico. ",
    "Pues eso, ",
    "Vale, a ver, ",
    "Buenas, compi. ",
    "Por favor, ",
    "Vamos al lío. ",
    "Quillo, ",
    "A efectos de planificación. ",
)
ACTIONS = (
    "regar las tomateras",
    "revisar el informe",
    "estudiar matemáticas",
    "sacar al perro",
    "recoger el paquete",
)
HOURS = ("tres", "cuatro", "cinco", "seis", "siete")
WEEK = "lunes martes miercoles jueves viernes".split()
GROUPS = (
    "retraso",
    "adelanto",
    "intervalo",
    "días",
    "excepciones",
    "listas",
    "alternativa",
    "rectificación",
    "condición",
    "tres horas",
)


def cases():
    for vi, ai, slot in itertools.product(range(len(VOICES)), range(5), range(5)):
        head = VOICES[vi]
        act = ACTIONS[ai]
        other = ACTIONS[(ai + slot % 4 + 1) % 5]
        hour = slot + 15
        h = HOURS[slot]
        t = f"{hour}:00"
        e = f"{hour + 1}:00"
        start = f"{head}mañana tengo que {act} a las {t}."
        yield (
            "retraso",
            act,
            t,
            [
                start,
                ("Mejor media hora después.", "Media hora más tarde.", "Mejor 30 minutos después.")[
                    vi % 3
                ],
            ],
        )
        yield (
            "adelanto",
            act,
            t,
            [
                start,
                (
                    "Adelántala 15 minutos.",
                    "Adelanta la primera un cuarto de hora.",
                    "Mejor un cuarto de hora antes.",
                )[vi % 3],
            ],
        )
        yield (
            "intervalo",
            act,
            t,
            [f"{head}tengo que {act} de {t} a {e}.", "Ponlo media hora más tarde."],
        )
        yield ("días", act, t, [f"{head}de lunes a viernes tengo que {act} a las {t}."])
        skip = ("salvo", "menos", "excepto")[vi % 3]
        yield (
            "excepciones",
            act,
            t,
            [f"{head}todos los días {skip} los sábados y domingos quiero {act} a las {t}."],
        )
        yield (
            "listas",
            (act, other),
            t,
            [f"{head}para mañana apunta: {act} a las {t} y {other} a las {e}."],
        )
        yield (
            "alternativa",
            act,
            t,
            [f"{head}quiero {act} a las {t} o a las {e}.", "Mejor la segunda."],
        )
        repair = ("perdón", "no, espera", "rectifico", "digo")[vi % 4]
        yield (
            "rectificación",
            act,
            t,
            [f"{head}mañana a las {h}, {repair}, a las {h} y cuarto de la tarde tengo que {act}."],
        )
        name = ("el correo", "los datos", "el aviso", "la factura")[vi % 4]
        yield (
            "condición",
            act,
            t,
            [f"{head}si me pasan {name}, tengo que {act} mañana a las {t}.", f"Ya tengo {name}."],
        )
        yield (
            "tres horas",
            act,
            t,
            [f"{head}tengo que {act} a las 08:00, a las {t} y a las 22:00 todos los días."],
        )


def init():
    global folder
    folder = tempfile.TemporaryDirectory()


def check(case):
    what, act, t, turns = case
    s = Session(folder.name, day="2026-12-21")
    hour = int(t[:2])

    def run(turn):
        state = s.send(turn)
        if (
            "error" in state
            or state["can_apply"]
            or not state["simulation_only"]
            or state["simulated_journal"]
        ):
            raise ValueError("Estado inesperado")
        return [r for r in state["drafts"] if r["status"] not in ("context", "cancelled")]

    initial = run(turns[0])
    rows = initial if len(turns) == 1 else run(turns[1])
    if len(turns) == 2:
        if len(initial) != 1 or len(rows) != 1 or initial[0]["id"] != rows[0]["id"]:
            return False
        if initial[0]["status"] != ("pending" if what in ("alternativa", "condición") else "draft"):
            return False
    expected = [act] if isinstance(act, str) else list(act)
    if what == "tres horas":
        expected *= 3
    if len(rows) != len(expected) or not all(
        norm(x) in norm(r["title"]) for x, r in zip(expected, rows)
    ):
        return False
    if not all(r["status"] == ("pending" if what == "condición" else "draft") for r in rows):
        return False
    times = [r["fields"].get("time") for r in rows]
    f = rows[0]["fields"]
    if what == "intervalo":
        return (
            times == [[f"{hour}:30"]]
            and f.get("end_time") == [f"{hour + 1}:30"]
            and "duration" not in f
        )
    if what == "tres horas":
        return times == [["08:00"], [t], ["22:00"]] and all(r["fields"].get("repeat") for r in rows)
    if what == "listas":
        return times == [[t], [f"{hour + 1}:00"]] and all(
            [norm(d) for d in r["fields"].get("date", [])] == ["manana"] for r in rows
        )
    if what in ("días", "excepciones"):
        return (
            times == [[t]]
            and [norm(x) for x in f.get("days", [])] == WEEK
            and f.get("repeat") == ["cada semana"]
        )
    if what == "condición":
        return (
            times == [[t]]
            and bool(initial[0]["details"].get("condition"))
            and not rows[0]["details"].get("condition")
        )
    target = {
        "alternativa": f"{hour + 1}:00",
        "retraso": f"{hour}:30",
        "adelanto": f"{hour - 1}:45",
        "rectificación": f"{hour}:15",
    }
    return (
        times == [[target[what]]]
        and "duration" not in f
        and (what == "alternativa" or [norm(d) for d in f.get("date", [])] == ["manana"])
    )


if __name__ == "__main__":
    data = list(cases())
    assert len(set(tuple(x[-1]) for x in data)) == len(data) == 3000
    passed = Counter()
    failed = Counter()
    with multiprocessing.get_context("spawn").Pool(4, initializer=init) as p:
        for x, ok in zip(data, p.imap(check, data, 12)):
            if ok:
                passed[x[0]] += 1
            else:
                failed[x[0]] += 1
                if "--fallos" in sys.argv and failed[x[0]] <= 3:
                    print("Fallo", x[0], x[-1], flush=True)
    for k in GROUPS:
        print(k, passed[k], "/", passed[k] + failed[k])
    print("Total", sum(passed.values()), "/", len(data))
