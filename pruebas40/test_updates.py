"""Integration with the same Python bootstrap that runs on Android."""

import json
import os
from pathlib import Path
import tempfile
import unittest

from consola import LANGUAGE, Session
import boot_local
import language_pack


class IndependentLanguage(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.data = os.environ["LIFEQUEST_DATA"]
        self.addCleanup(boot_local.configure, self.data, LANGUAGE, 44)

    def test_change_in_place_and_preserve_profile(self):
        # Warm caches, then change both an alias and a conditional cue without
        # re-importing the modules or resetting the conversation database.
        user = Session(self.root, day="2026-12-23")
        user.send("Cuando digo modo cueva quiero decir estudiar química")
        user.send("Recordar")
        self.assertIn("modo cueva", user.call("get")["expressions"])
        old = user.send("Mañana quiero ponerme las pilas con mates a las 18:00.")
        self.assertEqual(old["drafts"][0]["title"], "Estudiar matemáticas")
        updated = json.loads(Path(LANGUAGE).read_bytes())
        updated["acciones"]["Expresiones coloquiales"]["ponerme las pilas con mates"] = "repasar álgebra"
        updated["acciones"]["Estudios"]["modo cueva"] = "leer novelas"
        updated["giros"]["en cuanto vuelva mi compi"] = ["condición", "Depende de su regreso"]
        path = self.root / "update.json"
        path.write_text(json.dumps(updated), encoding="utf-8")
        boot_local.configure(self.data, str(path), 45)
        state = user.call("get")
        self.assertEqual(state["language_version"], 45)
        self.assertEqual(state["drafts"], old["drafts"])
        self.assertIn("modo cueva", state["expressions"])
        chat = Session(self.root, day="2026-12-23")
        r = chat.send("En cuanto vuelva mi compi, mañana quiero ponerme las pilas con mates a las 18:00.")
        self.assertEqual(r["drafts"][0]["title"], "Repasar álgebra")
        self.assertEqual(r["drafts"][0]["status"], "pending")
        r = Session(self.root, day="2026-12-23").send("Mañana quiero modo cueva a las 18:00.")
        self.assertEqual(r["drafts"][0]["title"], "Estudiar química")
        boot_local.release_data()
        boot_local.configure(self.data)
        self.assertEqual(language_pack.revision, 0)
        self.assertFalse(language_pack.TAREAS)
        self.assertTrue(Session(self.root).send("Quiero estudiar mañana a las 18:00.")["drafts"])
        boot_local.configure(self.data, LANGUAGE, 44)
        self.assertIn("modo cueva", Session(self.root).state["expressions"])
        self.assertNotIn("en cuanto vuelva mi compi", language_pack.GIROS)
        r = Session(self.root).send("Mañana quiero ponerme las pilas con mates a las 18:00.")
        self.assertEqual(r["drafts"][0]["title"], "Estudiar matemáticas")

    def test_malformed_data_never_activated(self):
        path = self.root / "bad.json"
        for raw in [b"{}", b"[]", b"\xff", b" "*(language_pack.MAX_BYTES+1),
                    b'{"a":1,"a":2}', b'{"formato":2}']:
            path.write_bytes(raw)
            self.assertFalse(language_pack.validate_file(path))
        for value in (["ejecutar","test"], ["duda", "uno\ndos"], [[], "texto"]):
            spec = json.loads(Path(LANGUAGE).read_bytes())
            spec["giros"]["otro giro"] = value
            path.write_text(json.dumps(spec))
            self.assertFalse(language_pack.validate_file(path))
            with self.assertRaises(ValueError):
                boot_local.configure(self.data, str(path), 45)
            self.assertEqual(language_pack.revision, 44)
        spec = json.loads(Path(LANGUAGE).read_bytes())
        spec["acciones"]["Estudios"]["(.*)+"] = "hacer la compra"
        path.write_text(json.dumps(spec))
        self.assertFalse(language_pack.validate_file(path))

