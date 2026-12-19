"""Pass tokenizer.json from sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2.
Writes to the current directory so the bundled vocabulary stays intact."""

import gzip, json, sys
from pathlib import Path
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from consola import Embeddings
import language40 as lang

if __name__ == "__main__":
    with open(sys.argv[1], encoding="utf-8") as f:
        vocab = json.load(f)["model"]["vocab"]
    subset = [
        (w, i, s)
        for i, (w, s) in enumerate(vocab)
        if all(ord(c) < 592 or c in "▁’—…–" for c in w)
    ]
    lang.ROOT = Path.cwd()
    with gzip.open("vocab40.gz", "wt", encoding="utf-8") as f:
        json.dump(subset, f, ensure_ascii=False, separators=(",", ":"))
    backend = Embeddings()
    np.save("meanings40.npy", np.stack([lang.vector(backend, t) for t in lang.BANK]))
