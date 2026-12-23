"""Vocabulario incluido y aprendido, por el adaptador local real."""

from tempfile import TemporaryDirectory
import json
import re
import unittest
from consola import HERE, Session
from expressions42 import PhraseIndex, expand
from frases43 import SECCIONES, TAREAS
from giros43 import GIROS
from language40 import PHRASES, key
from mobile40 import _open
from spanish42 import LOCAL


def name(number):
    return "modo prueba z" + "".join(chr(97 + (number // 26**n) % 26) for n in (2, 1, 0))


class Test43(unittest.TestCase):
    def setUp(self):
        d = TemporaryDirectory()
        self.addCleanup(d.cleanup)
        self.directory = d.name
        self.chat = self.new()

    def new(self):
        return Session(self.directory, day="2026-12-22")

    def only(self, text):
        r = self.new().send(text)
        self.assertNotIn("expression_prompt", r)
        rows = [x for x in r["drafts"] if x["status"] not in ("context", "cancelled")]
        self.assertEqual(len(rows), 1, text)
        return rows[0]

    def test_3000(self):
        catalog = self.chat.call("catalog")["groups"]
        self.assertEqual(catalog.pop("Giros y contexto"), GIROS)
        self.assertEqual(catalog, SECCIONES)
        keys = [key(phrase) for group in catalog.values() for phrase in group]
        self.assertGreaterEqual(len(keys), 3000)
        self.assertEqual(len(set(keys)), len(keys))
        self.assertFalse(set(keys) & {key(a) for a in (*LOCAL, *PHRASES, *GIROS)})
        self.assertEqual(len(TAREAS), len(keys))
        self.assertGreater(len(set(TAREAS.values())), 800)
        for word, value in TAREAS.items():
            self.assertNotEqual(key(word), key(value))
            self.assertNotRegex(word, r"\d")
        self.assertEqual(self.chat.state["expressions"], {})

    def test_literal(self):
        words = {
            "café": "descansar",
            "café largo": "leer",
            "café-largo": "estudiar",
            "año": "planificar",
        }
        t = "Café  largo. Cafe\u0301, CAFÉ-LARGO, año, ano y cafetería"
        matched = list(PhraseIndex(words).find(t))
        self.assertEqual(
            [x[-1] for x in matched], ["leer", "descansar", "estudiar", "planificar"]
        )
        self.assertEqual(
            [t[i:j] for i, j, *_ in matched],
            ["Café  largo", "Cafe\u0301", "CAFÉ-LARGO", "año"],
        )
        self.assertFalse(list(expand("un supercafé o café2", words)))

    def test_large_profile(self):
        s = self.chat
        data = {name(i): "leer novelas" for i in range(4096)}
        tag = s.state["expressions_tag"]
        saved = s.call("expressions", before=tag, entries=data)
        self.assertEqual(saved["expressions"], data)
        newer = saved["expressions_tag"]
        self.assertNotEqual(tag, newer)
        self.assertEqual(s.call("expressions", before=tag, entries={})["status"], 409)
        self.assertFalse(s.call("new", uid="persona_distinta")["expressions"])
        _open.cache_clear()
        self.assertEqual(s.call("get")["expressions"], data)
        result = s.send(
            f"Mañana quiero {name(4095)} a las 18:00.", expressions_tag=newer
        )
        self.assertNotIn("expressions", result)
        self.assertEqual(result["drafts"][0]["title"], "Leer novelas")
        self.assertEqual(result["drafts"][0]["fields"]["time"], ["18:00"])
        s.send(
            "Cuando digo modo cueva quiero decir estudiar química",
            expressions_tag=newer,
        )
        inc = s.send("Recordar", expressions_tag=newer)
        self.assertEqual(len(inc["expressions"]), 4097)
        self.assertEqual(inc["expressions"]["modo cueva"], "estudiar química")
        self.assertNotEqual(inc["expressions_tag"], newer)
        s.send("Olvida la expresión modo cueva")
        self.assertEqual(s.call("get")["expressions"], data)

    def test_legacy_and_conflict(self):
        legacy = {name(i): "leer novelas" for i in range(128)}
        self.assertEqual(self.chat.call("get", legacy=legacy)["expressions"], legacy)
        more = {**legacy, "modo playa": "hacer deporte"}
        self.assertEqual(
            self.chat.call("expressions", before=legacy, entries=more)["expressions"],
            more,
        )
        bad = self.chat.call(
            "expressions", before=more, entries={**more, "modo plaYa": "entrenar"}
        )
        self.assertEqual(bad["status"], 422)
        self.assertEqual(self.chat.call("get", legacy=legacy)["expressions"], more)
        self.assertEqual(
            self.chat.call(
                "expressions", before=more, entries={**more, "otro": "cancelar todo"}
            )["status"],
            422,
        )

    def test_override_then_restore(self):
        self.chat.send(
            "Cuando digo ponerme las pilas con mates quiero decir leer novelas"
        )
        self.chat.send("Recordar")
        self.assertEqual(
            self.only("Mañana quiero ponerme las pilas con mates a las 15:00.")[
                "title"
            ],
            "Leer novelas",
        )
        self.new().send("Olvida la expresión ponerme las pilas con mates")
        self.assertEqual(
            self.only("Mañana quiero ponerme las pilas con mates a las 15:00.")[
                "title"
            ],
            "Estudiar matemáticas",
        )

    def test_definitions_and_drafts(self):
        texts = json.loads((HERE / "dictados.json").read_text(encoding="utf-8"))
        self.assertEqual(len(texts), 7)
        all_matches = set()
        for text in texts:
            plain = key(re.sub(r"[^\w]+", " ", text))
            matches = {w for w in GIROS if re.search(r"\b" + key(w) + r"\b", plain)}
            self.assertGreaterEqual(len(matches), 10)
            all_matches.update(matches)
        self.assertGreaterEqual(len(all_matches), 250)
        for phrase in GIROS:
            with self.subTest(phrase=phrase):
                z = self.new().send(f"¿Qué significa {phrase}?")
                self.assertEqual(z["result"]["kind"], "dictionary")
                self.assertFalse(z["drafts"])
        s = self.new()
        original = s.send("Quiero estudiar mañana a las 17:00.")
        z = s.send("¿Qué significa estoy en modo cero ganas?")
        self.assertEqual(z["drafts"], original["drafts"])
        self.assertIn("ganas", z["result"]["answer"])

    def test_doubt(self):
        for text in [
            "Quiero ir al gimnasio, ni está confirmado ni nada.",
            "A ver hijo que te digo yo, mira, solo se me ha pasao por la cabeza ir a por pan.",
            "Tengo que pasar por casa de mi hermana a llevarle unos papeles o unos membrillos, no lo des por seguro.",
            "Hoy quiero hacer un mandaíllo pero no lo des por seguro todavía.",
            "Mañana quiero preguntar qué parte me toca a las 18:00, pero no lo des por hecho.",
            "Tengo que pasar por casa de mi hermana, no sé si estará.",
        ]:
            with self.subTest(text=text):
                self.assertEqual(self.only(text)["status"], "pending")

    def test_timing(self):
        r = self.only("Mañana quiero regar las macetas antes de que cante el gallo.")
        self.assertNotIn("time", r["fields"])
        self.assertEqual(r["fields"]["period"], ["muy temprano"])
        self.assertEqual(r["title"], "Regar las macetas")
        for text, clause in [
            (
                "Hoy quiero dejar encaminado lo del informe en cuanto tenga los datos.",
                "en cuanto tenga los datos",
            ),
            (
                "Si escampa, mañana quiero contestar al correo pendiente a las 18:00.",
                "Si escampa",
            ),
            ("Quiero empollar mates si saco un rato.", "si saco un rato"),
        ]:
            row = self.only(text)
            self.assertEqual(row["status"], "pending")
            self.assertEqual(row["details"]["condition"], clause)

    def test_exclusion(self):
        for text in [
            "Quiero darme un garbeo mañana, eso no es faena ni es na.",
            "No me apuntes lo de ir a por pan si no hace falta.",
            "Lo que sí que no necesito que me metas como tarea es ponerme con el informe.",
            "Me hago un lío que pa qué.",
        ]:
            z = self.new().send(text)
            self.assertFalse(
                [c for c in z["drafts"] if c["status"] in ("draft", "pending")], text
            )
        self.assertEqual(
            self.only(
                "Hoy quiero regar las plantas, pero no me apuntes lo de estar en discord."
            )["title"],
            "Regar las plantas",
        )

    def test_purpose(self):
        row = self.only("Mañana quiero hacerme el táper para el trabajo a las 18:00.")
        self.assertEqual(row["title"], "Preparar la comida para llevar")
        self.assertEqual(row["fields"]["time"], ["18:00"])
