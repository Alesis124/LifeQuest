"""Prueba las cuatro variantes de las expresiones con la biblioteca real."""
import argparse
import json
from collections import Counter
import sys
import time
import banco43
from frases43 import TAREAS
import rust45


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--muestra", type=int, help="Expresiones por variante")
    args = parser.parse_args()
    words = list(TAREAS.items())
    if args.muestra:
        words = words[:args.muestra]
    assert len(words) >= (1 if args.muestra else 3000)
    stats = {}
    start = time.perf_counter()
    for mode in ("directas", "exclusiones", "dudas", "condiciones"):
        banco43.setup()
        old = sys.argv
        sys.argv = [old[0], "--" + mode]
        try:
            bucket = Counter()
            for word in words:
                calls = rust45.diagnostics()[2]
                kind, info = banco43.one(word)
                if info and bucket[kind] < 2:
                    print(mode, kind, info)
                bucket[kind] += 1
                if rust45.status() != "rust45" or rust45.diagnostics()[2] <= calls:
                    raise RuntimeError(rust45.diagnostics())
            stats[mode] = dict(bucket)
            print(mode, dict(bucket), rust45.diagnostics(), flush=True)
        finally:
            sys.argv = old
            banco43.folder.cleanup()
    print(json.dumps({"resultados":stats, "segundos":round(time.perf_counter()-start,2)}))
    return int(any(s.get("bien") != len(words) for s in stats.values()))


if __name__ == "__main__":
    sys.exit(main())
