"""Deterministic tests of the JSON adapter, in the same format as Android."""

from consola import Session, Embeddings, HERE
import unittest, json, tempfile, os
from language40 import lookup, encode_sentence
from text_features import tokens


class TestAdapter(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.s = Session(self.tmp.name, day="2026-12-18")

    def send(self, t, **kwargs):
        v = self.s.send(t, **kwargs)
        self.assertNotIn("error", v)
        self.assertEqual(v["engine_version"], 40)
        self.assertTrue(v["simulation_only"])
        self.assertFalse(v["can_apply"] or v["result"]["can_apply"])
        self.assertFalse(v["simulated_journal"])
        return [r for r in v["drafts"] if r["status"] not in ("context", "cancelled")]

    def test_siete_dictados(self):
        cases = json.loads((HERE / "dictados.json").read_text(encoding="utf-8"))
        self.assertEqual(len(cases), 7)
        for i, (text, (drafts, pending)) in enumerate(
            zip(cases, [(0, 2), (0, 3), (0, 2), (3, 2), (5, 0), (9, 1), (3, 2)])
        ):
            with self.subTest(case=i + 1):
                self.s = Session(self.tmp.name, day="2026-12-18")
                rows = self.send(text)
                self.assertEqual([x["status"] for x in rows].count("draft"), drafts)
                self.assertEqual([x["status"] for x in rows].count("pending"), pending)
                if i == 1:
                    self.assertIn(
                        "en cuanto tenga los datos", rows[0]["details"]["condition"]
                    )
                if i == 2:
                    self.assertEqual(rows[0]["details"]["condition"], "si escampa")
                if i == 3:
                    self.assertEqual(rows[0]["fields"]["end_time"], ["12:30"])
                if i == 4:
                    self.assertEqual(rows[0]["fields"]["duration"], [5])
                    self.assertEqual(rows[3]["fields"]["duration"], [120])
                if i == 5:
                    self.assertEqual(sum("perro" in r["title"] for r in rows), 3)
                if i == 6:
                    self.assertEqual(rows[0]["fields"]["time"], ["08:15"])

    def test_16000_sin_corte(self):
        start = "Tengo que comprar pan hoy a las 10:00.\n"
        end = "\nMañana tengo que llamar a María a las 17:30."
        t = (
            start
            + ("Bueno, la verdad es que solo estoy pensando en voz alta. " * 290)[
                : 16000 - len(start) - len(end)
            ]
            + end
        )
        self.assertGreater(len(tokens(t)), 2048)
        self.assertEqual(len(t), 16000)
        rows = self.send(t)
        self.assertEqual([r["fields"]["time"] for r in rows], [["10:00"], ["17:30"]])
        for r in rows:
            self.assertEqual(t[slice(*r["source"])].lower(), r["title"].lower())
        self.assertIn("por partes", self.s.state["result"]["answer"])

    def test_exceso_rechazado_antes_de_crear(self):
        self.assertEqual(self.s.send("a" * 16001)["status"], 422)
        self.assertEqual(self.s.call("get")["revision"], 0)

    def test_hora_y_expresion(self):
        t = "Tengo que pegarle un toque a Ana a las seis y veinte de la tarde."
        (row,) = self.send(t)
        self.assertIn("llamar a ana", self.s.state["result"]["answer"].lower())
        self.assertEqual(row["fields"]["time"], ["18:20"])
        self.assertIn("toque", t[slice(*row["source"])])

    def test_condicion(self):
        (row,) = self.send("Si deja de llover, tengo que ir al huerto a las 17:00.")
        self.assertEqual(row["status"], "pending")
        self.assertEqual(row["details"]["condition"].lower(), "si deja de llover")

    def test_reparacion_hablada(self):
        (row,) = self.send(
            "Mañana a las 19:00, perdón, quería decir a las 19:25. Preparar el examen."
        )
        self.assertEqual(row["fields"]["time"], ["19:25"])
        self.assertEqual(row["title"].lower(), "preparar el examen")

    def test_cortesia(self):
        (row,) = self.send(
            "Oiga, si es tan amable, anote recoger el arreglo a las 18:00."
        )
        self.assertEqual(row["status"], "draft")

    def test_alias_propio(self):
        a = {"modo biblioteca": "estudiar matemáticas"}
        self.assertTrue(
            self.s.call(
                "validate", alias="modo biblioteca", meaning=a["modo biblioteca"]
            )["valid"]
        )
        (row,) = self.send(
            "Si escampa, mañana quiero modo biblioteca a las 13:15.", aliases=a
        )
        self.assertEqual(row["title"].lower(), "estudiar matemáticas")
        self.assertEqual(row["status"], "pending")

    def test_alias_no_anula_negacion(self):
        self.assertFalse(
            self.s.call("validate", alias="no", meaning="ir a casa")["valid"]
        )
        self.assertEqual(
            self.send(
                "No me apuntes modo biblioteca hoy a las 17:00.",
                aliases={"modo biblioteca": "estudiar matemáticas"},
            ),
            [],
        )

    def test_diccionario(self):
        self.assertFalse(self.send("¿Qué significa acequia?"))
        self.assertIn("riego", self.s.state["result"]["answer"].lower())
        self.assertEqual(lookup("revisando", True)[0], "revisar")
        self.assertFalse(self.send("¿Qué significa zzzqqqrx?"))
        self.assertIn("No encuentro", self.s.state["result"]["answer"])

    def test_desambiguacion(self):
        (row,) = self.send("Mañana a las nueve y veinte tengo que estudiar.")
        self.assertEqual(row["status"], "pending")
        self.assertEqual(row["details"]["clock_choices"], ["09:20", "21:20"])

    def test_reintento_y_borrado(self):
        msg = "Mañana tengo que llamar a Ana a las 13:20."
        self.send(msg, request_id="idpeticion123")
        self.assertEqual(
            self.s.call("turn", text=msg, revision=0, request_id="idpeticion123"),
            self.s.state,
        )
        self.assertEqual(
            self.s.call("turn", text="Otro", revision=0, request_id="idpeticion123")[
                "status"
            ],
            409,
        )
        self.assertEqual(self.s.call("get")["history"][0]["text"], msg)
        self.assertEqual(self.s.call("get", uid="otra_persona")["status"], 404)
        self.assertTrue(self.s.call("delete")["deleted"])
        self.assertEqual(self.s.call("get")["status"], 404)

    def test_apoyo_sin_tareas(self):
        self.send("Tengo que estudiar a las 10:00.")
        self.assertEqual(self.send("Quiero hacerme daño."), [])
        self.assertEqual(self.s.state["result"]["kind"], "support")
        self.assertFalse(self.s.call("get")["drafts"])

    @unittest.skipUnless(
        os.environ.get("LIFEQUEST_ONNX") == "1", "Requiere onnxruntime"
    )
    def test_semantica(self):
        self.s.model = Embeddings()
        v = self.s.model.embed(",".join(map(str, encode_sentence("hacer ejercicio"))))
        self.assertEqual(len(v), 384)
        self.assertAlmostEqual(float(v @ v), 1.0, places=4)
        self.send(
            "Tengo que ir al gimnasio a las 17:00 y tengo que estudiar a las 18:00."
        )
        rows = self.send("Busca en mi borrador algo sobre deporte.")
        self.assertEqual(len(rows), 2)
        self.assertIn("gimnasio", self.s.state["result"]["answer"])
        self.assertNotIn("estudiar", self.s.state["result"]["answer"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
