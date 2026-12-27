"""Write local, ephemeral fixtures for the standalone Rust example check45."""
import json
import sys
import struct
import numpy as np
from consola import HERE
import neural
from pack_path import ROOT
import rust45


def generate(out):
    examples = json.loads((HERE / "dictados.json").read_text(encoding="utf-8"))
    samples = [neural.encode(t) for t in examples]
    rng = np.random.default_rng(20261226)
    for n in (1, 7, 63, 64, 65, 129, 256):
        x = rng.integers(0, 2048, (n, 13), dtype=np.int64)
        x[:,0] *= 2
        samples.append(x)
    for name in ("model2", "model3", "model4", "slot_joint_enc"):
        with np.load(ROOT / (name + ".npz"), allow_pickle=False) as archive:
            model = dict(archive)
        out.write(rust45._pack(model).packed.astype("<f4").tobytes())
        for x in samples:
            out.write(struct.pack("<I", len(x)))
            out.write(x.astype("<i8").tobytes())
            for y in neural._reference(model, x):
                out.write(y.astype("<f4").tobytes())
        out.write(struct.pack("<I", 0))


if __name__ == "__main__":
    if sys.stdout.isatty():
        raise SystemExit("Redirige la salida binaria a un archivo temporal.")
    generate(sys.stdout.buffer)
