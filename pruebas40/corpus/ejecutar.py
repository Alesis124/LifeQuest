"""Evalúa el servicio local real. Cada conversación utiliza una sesión nueva sin catálogo."""

import multiprocessing, argparse, concurrent.futures, hashlib, json, os, sys, tempfile, time
from pathlib import Path

for key in ("OMP_NUM_THREADS", "MKL_NUM_THREADS", "OPENBLAS_NUM_THREADS"):
    os.environ[key] = "1"
ROOT = Path(__file__).resolve().parent
DIGEST = "1b287319c7931782d0b337b3b459c21755011f745c4f425a22ef8f0a505fbd7a"


def init(path, version):
    global service, tmp
    sys.path.insert(0, str(Path(path)))
    import mobile40 as integration14

    tmp = tempfile.TemporaryDirectory()
    service = getattr(integration14, "MobileService" + str(version))(
        Path(tmp.name) / "tests.db", lambda uid: (0, None), day=lambda: "2026-12-17"
    )


def run(row):
    uid = "sintetico_" + row["id"]
    session = service.create(uid)
    result = {"id": row["id"], "version": session["engine_version"], "turnos": []}
    try:
        for i, turn in enumerate(row["turnos"]):
            session = service.turn(
                uid,
                session["session_id"],
                session["revision"],
                "prueba-" + row["id"] + "-" + str(i),
                turn["texto"],
            )
            cards = [
                {
                    k: v
                    for k, v in c.items()
                    if k
                    in ("title", "fields", "status", "details", "source", "evidence")
                }
                for c in session["drafts"]
                if c["status"] not in ("context", "cancelled")
            ]
            safe = (
                session["simulation_only"] is True
                and session["can_apply"] is False
                and not session["simulated_journal"]
                and session["result"]["can_apply"] is False
            )
            result["turnos"].append(
                dict(
                    tarjetas=cards,
                    modo_simulacion=safe,
                    tipo=session["result"]["kind"],
                    respuesta=session["result"]["answer"],
                )
            )
    except Exception as exc:
        result["error"] = type(exc).__name__ + " " + str(exc)[:240]
    finally:
        service.delete(uid, session["session_id"], session["revision"])
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("version", type=int, choices=[40, 41])
    parser.add_argument("grupo", choices=["ajuste", "reserva", "control", "libres"])
    parser.add_argument("--motor", type=Path)
    parser.add_argument("--procesos", type=int, default=2)
    parser.add_argument("--salida", type=Path, default=ROOT / "repeticion")
    args = parser.parse_args()
    motor = (args.motor or ROOT.parents[1] / "android/app/src/main/python").resolve()
    assert any(
        (motor / f).is_file() for f in ("integration14.py", "integration14.pyc")
    ), str(motor)
    data = (
        ROOT
        / (
            args.grupo + ".jsonl"
            if args.grupo in ("libres", "control")
            else "casos.jsonl"
        )
    ).read_bytes()
    if hashlib.sha256(data).hexdigest() != {
        "libres": "4809d6958d4d0a6fbfcff8a7a8f79bffc4c3c0ad145e120cfc182d2d985d6552",
        "control": "a786c82aec8d62269e8786c1b8d7e19b8226a84a368506893909eb11e8338550",
    }.get(args.grupo, DIGEST):
        raise RuntimeError("Los casos no coinciden con la edición original.")
    rows = [d for d in map(json.loads, data.splitlines()) if d["grupo"] == args.grupo]
    args.salida.mkdir(parents=True, exist_ok=True)
    file = args.salida / f"v{args.version}-{args.grupo}.jsonl"
    start = time.monotonic()
    with (
        concurrent.futures.ProcessPoolExecutor(
            mp_context=multiprocessing.get_context("spawn"),
            max_workers=args.procesos,
            initializer=init,
            initargs=(motor, args.version),
        ) as pool,
        file.with_suffix(".tmp").open("w", encoding="utf8", newline="\n") as out,
    ):
        for i, res in enumerate(pool.map(run, rows, chunksize=4), 1):
            assert res["version"] == args.version
            print(json.dumps(res, ensure_ascii=False), file=out)
            if i % 100 == 0 or i == len(rows):
                out.flush()
                print(
                    i,
                    "/",
                    len(rows),
                    round(time.monotonic() - start, 1),
                    "s",
                    flush=True,
                )
    file.with_suffix(".tmp").replace(file)


if __name__ == "__main__":
    main()
