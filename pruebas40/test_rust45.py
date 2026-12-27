"""Adapter and fallback tests. Set LIFEQUEST_RUST45_LIB to a host build for parity."""
from unittest.mock import patch
import os
import tempfile
import unittest

import numpy as np
from consola import Session
from pack_path import ROOT
import neural
import rust45


class TestFallback(unittest.TestCase):
    def test_no_library(self):
        with patch.multiple(rust45, _lib=None, _ready=False, _attempted=False, _reason="reset"):
            with tempfile.TemporaryDirectory() as path:
                rust45.configure(path)
                self.assertEqual(rust45.diagnostics()[:2], ("numpy", "unavailable"))
                with np.load(ROOT / "model2.npz", allow_pickle=False) as archive:
                    m = dict(archive)
                self.assertIs(rust45.prepare(m, neural._reference), m)
                self.assertIsNone(rust45.forward(m, neural.encode("Comprar pan"), True))
                self.assertEqual(len(neural.predict(m, ["Comprar pan"])), 1)


@unittest.skipUnless(os.environ.get("LIFEQUEST_RUST45_LIB"), "Requiere biblioteca nativa local")
class TestRust45(unittest.TestCase):
    def setUp(self):
        self.m = neural.load(ROOT / "model2.npz")
        self.assertEqual(rust45.status(), "rust45", rust45.diagnostics())

    def test_classifier_and_encoder(self):
        x = neural.encode("Si deja de llover, tengo que ir al huerto a las 17:00.")
        for name in ("model2", "model3", "model4", "slot_joint_enc"):
            with self.subTest(model=name):
                m = neural.load(ROOT / (name + ".npz"))
                expected = neural._reference(m, x)
                actual = rust45.forward(m, x, True)
                self.assertIsNotNone(actual)
                for a, b in zip(actual, expected):
                    np.testing.assert_allclose(a, b, atol=1e-4, rtol=2e-4)
                np.testing.assert_allclose(rust45.forward(m, x, False), expected[0],
                                           atol=1e-4, rtol=2e-4)

    def test_toggle(self):
        with tempfile.TemporaryDirectory() as path:
            s = Session(path, day="2026-12-22")
            count = rust45.diagnostics()[2]
            before = s.send("Tengo que comprar pan hoy a las 10:00.", classic=True)
            self.assertEqual(before["inference_backend"], "numpy")
            self.assertTrue(before["rust45_available"])
            self.assertEqual(count, rust45.diagnostics()[2])
            after = s.send("Mañana quiero llamar a Juan a las 19:25.")
            self.assertEqual(after["session_id"], before["session_id"])
            self.assertEqual(after["inference_backend"], "rust45")
            self.assertGreater(rust45.diagnostics()[2], count)
            self.assertIn(before["drafts"][0]["title"], [r["title"] for r in after["drafts"]])
            self.assertFalse(after["can_apply"])

    def test_recoverable_error(self):
        with patch.multiple(rust45, _lib=rust45._lib, _ready=True, _attempted=True, _reason="ok"):
            x = neural.encode("Tengo que comprar pan")
            x[0, 0] = 4096
            self.assertIsNone(rust45.forward(self.m, x, True))
            self.assertEqual(rust45.diagnostics()[:2], ("numpy", "inference"))
            self.assertEqual(len(neural.predict(self.m, ["Tengo que comprar pan"])), 1)

    def test_probe_rejects_bad_numerics(self):
        with patch.multiple(rust45, _lib=rust45._lib, _ready=False, _attempted=True, _reason="reset"):
            with patch.object(rust45, "_invoke", return_value=(np.array([np.nan]),) * 3):
                self.assertIs(rust45.prepare(self.m, neural._reference), self.m)
                self.assertEqual(rust45.diagnostics()[:2], ("numpy", "model_or_probe"))


if __name__ == "__main__":
    unittest.main()
