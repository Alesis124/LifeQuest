"""Reproduce the scores without downloading or training anything."""

from collections import Counter
import sys
from pathlib import Path
from evaluar import calificar, leer

root = Path(__file__).resolve().parent
directory = Path(sys.argv[1]) if len(sys.argv) > 1 else root.parent / "resultados"
version = 41 if (directory / "v41-ajuste.jsonl").exists() else 40
total = Counter()
for g in ["ajuste", "reserva", "control", "libres"]:
    data = leer(root / (g + ".jsonl" if g in ("libres", "control") else "casos.jsonl"))
    data = {i: r for i, r in data.items() if r["grupo"] == g}
    rs = leer(directory / f"v{version}-{g}.jsonl")
    if set(data) != set(rs):
        raise ValueError("Resultados incompletos para " + g)
    scores = {i: calificar(data[i], r) for i, r in rs.items()}
    for i, err in scores.items():
        if err:
            print(i, ", ".join(err))
    passed = sum(not e for e in scores.values())
    print(g, passed, "/", len(scores))
    total["n"] += len(scores)
    total["ok"] += passed
print("Total", total["ok"], "/", total["n"])
