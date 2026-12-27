"""Measure warm turns, not app launch. Does not connect to any external service."""
from statistics import median
from time import perf_counter_ns
import argparse
import json
import os
import platform
import tempfile

from consola import Session, Embeddings, HERE
from pack_path import ROOT
import neural
import numpy as np
import rust45


def summary(response):
    return response["result"].get("answer"), [
        tuple(r.get(f) for f in ("status", "title", "source", "fields", "details"))
        for r in response["drafts"]
    ]


def sample(text, backend, pairs):
    times = {True: [], False: []}
    expected = None
    with tempfile.TemporaryDirectory() as folder:
        for i in range(-1, pairs):
            for classic in ((True, False) if i % 2 == 0 else (False, True)):
                session = Session(folder, backend, day="2026-12-22")
                calls = rust45.diagnostics()[2]
                start = perf_counter_ns()
                r = session.send(text, classic=classic)
                dt = (perf_counter_ns() - start) / 1e6
                if "error" in r or r.get("inference_backend") != ("numpy" if classic else "rust45"):
                    raise RuntimeError(rust45.diagnostics())
                if (rust45.diagnostics()[2] == calls) != classic:
                    raise RuntimeError("El turno no usó el motor previsto.")
                if not r["simulation_only"] or r["can_apply"]:
                    raise ValueError("Se esperaba un borrador de prueba")
                actual = summary(r)
                if expected is not None and actual != expected:
                    raise ValueError("Hay diferencias en los borradores o la respuesta.")
                expected = actual
                if i >= 0:
                    times[classic].append(dt)
    return [median(times[mode]) for mode in (True, False)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pares", type=int, default=9)
    args = parser.parse_args()
    if args.pares < 1:
        parser.error("--pares debe ser positivo")
    backend = Embeddings() if os.environ.get("LIFEQUEST_ONNX") == "1" else None
    print("CPU", platform.machine(), "NumPy", np.__version__, "ONNX", bool(backend),
          "pares", args.pares, flush=True)
    short = [
        "Tengo que comprar pan hoy a las 10:00.",
        "Si escampa, mañana quiero echar agua a las matas a las 17:00.",
        "Oye, mañana tengo que ponerme con mates a las 17:15, pero no lo des por hecho.",
        "A ver, mañana a las 19:00, perdón, quería decir a las 19:25. Preparar el examen.",
    ]
    long = json.loads((HERE / "dictados.json").read_text(encoding="utf-8"))
    print("Grupo, caso, caracteres, clásico (ms), Rust (ms)")
    for name, examples in [("cortos", short), ("dictados", long)]:
        results = []
        for i, t in enumerate(examples):
            a, b = sample(t, backend, args.pares)
            print(f"{name}, {i+1}, {len(t)}, {a:.3f}, {b:.3f}", flush=True)
            results.append((a, b))
        a, b = (median(items) for items in zip(*results))
        print(f"Mediana de las medianas de {name}: {a:.2f} ms → {b:.2f} ms ({(b/a-1)*100:+.1f}%)")
    model = neural.load(ROOT / "model2.npz")
    x = neural.encode(short[1])
    times = [[], []]
    for i in range(22):
        for j in (i % 2, 1 - i % 2):
            start = perf_counter_ns()
            for _ in range(10):
                out = neural._reference(model, x) if j == 0 else rust45.forward(model, x, True)
            if out is None:
                raise RuntimeError("Sin biblioteca nativa")
            if i >= 2:
                times[j].append((perf_counter_ns() - start) / 1e7)
    a, b = map(median, times)
    print(f"Solo model2, {len(x)} tokens: {a:.3f} ms → {b:.3f} ms")


if __name__ == "__main__":
    main()
