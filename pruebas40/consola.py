"""Consola opcional de diagnóstico. La aplicación Android no usa este programa."""

import os, sys, json, tempfile, uuid
from pathlib import Path
from datetime import date

HERE = Path(__file__).resolve().parent
MAIN = HERE.parent / "android/app/src/main"
sys.path.insert(0, os.environ.get("LIFEQUEST_TEST_ENGINE", str(MAIN / "python")))
import language_pack
# Only the host test adapter reads this source folder. The APK has no such asset.
LANGUAGE = os.environ.get("LIFEQUEST_LANGUAGE", str(HERE.parents[1] / "LifeQuest-IA/ia/lenguaje.json"))
if LANGUAGE:
    language_pack.activate(LANGUAGE, 44)
from mobile40 import dispatch


class Embeddings:
    """Implementation of the same interface as Embedding40.kt, for CPU checks."""

    def __init__(self):
        import onnxruntime as rt

        opts = rt.SessionOptions()
        opts.intra_op_num_threads = 2
        opts.inter_op_num_threads = 1
        opts.graph_optimization_level = rt.GraphOptimizationLevel.ORT_ENABLE_BASIC
        self.model = rt.InferenceSession(
            str(Path(os.environ["LIFEQUEST_DATA"]) / "semantica40.onnx"),
            opts,
            providers=["CPUExecutionProvider"],
        )

    def embed(self, ids):
        import numpy as np

        x = np.array([list(map(int, ids.split(",")))], dtype=np.int64)
        output = self.model.run(
            None,
            {
                "input_ids": x,
                "attention_mask": np.ones_like(x),
                "token_type_ids": np.zeros_like(x),
            },
        )[0][0].mean(0)
        return output / np.linalg.norm(output)


class Session:
    def __init__(self, directory, semantic=None, day=None):
        self.path = str(directory)
        self.model = semantic
        self.day = day
        self.state = self.call("new")

    def call(self, op, **kwargs):
        req = dict(op=op, uid="offline", day=self.day or date.today().isoformat())
        if op not in ("new", "validate"):
            req.update(sid=self.state["session_id"], revision=self.state["revision"])
        if op == "turn":
            req["request_id"] = uuid.uuid4().hex
        req.update(kwargs)
        return json.loads(
            dispatch(json.dumps(req, ensure_ascii=False), self.path, self.model)
        )

    def send(self, t, **kwargs):
        reply = self.call("turn", text=t, **kwargs)
        if "error" not in reply:
            self.state = reply
        return reply


def main():
    backend = Embeddings() if "--semantica" in sys.argv else None
    with tempfile.TemporaryDirectory() as d:
        s = Session(d, backend)
        print("LifeQuest IA", s.state.get("language_version", s.state["engine_version"]), "· /nuevo · /salir · sesión temporal de prueba")
        while True:
            try:
                t = input("\nTú > ")
            except (EOFError, KeyboardInterrupt):
                break
            if t == "/salir":
                break
            if t == "/nuevo":
                s = Session(d, backend)
                continue
            if not t.strip():
                continue
            v = s.send(t)
            print(v.get("result", {}).get("answer", v.get("error")))


if __name__ == "__main__":
    main()
