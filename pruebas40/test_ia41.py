"""Hand-written counterexamples for the Spanish conversation, independent of banco41."""

import json
import tempfile
import unittest

from consola import HERE, Session
from text_features import norm


class Spanish41(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.s = Session(folder.name, day="2026-12-21")

    def send(self, t, **kwargs):
        z = self.s.send(t, **kwargs)
        self.assertNotIn("error", z)
        self.assertFalse(z["can_apply"] or z["result"]["can_apply"] or z["simulated_journal"])
        self.assertEqual(z["engine_version"], 41)
        self.reply = z["result"]["answer"]
        self.kind = z["result"]["kind"]
        for r in z["drafts"]:
            if r.get("origin_turn") == z.get("revision"):
                self.assertTrue(0 <= r["source"][0] < r["source"][1] <= len(t))
                for e in r["evidence"]:
                    if "text" in e and "source" in e:
                        self.assertEqual(t[slice(*e["source"])], e["text"])
        return [r for r in z["drafts"] if r["status"] not in ("context", "cancelled")]

    def test_scoped_veto(self):
        rows = self.send(
            "Apunta dos cosas. Trenzar la soga a las 10:35. Esquilar las ovejas a las 15:20. Lo de sacar el rebaño ya está hecho, no lo apuntes."
        )
        self.assertEqual(len(rows), 2)
        self.assertEqual(
            self.send("Tengo que salir a las 16:00 pero no me apuntes nada todavía."), rows
        )

    def test_last_activity(self):
        rows = self.send(
            "Apúntame ir a la tienda mañana a las 12:00. El viernes tengo que llevar flores a las 10:00, pero no lo apuntes."
        )
        self.assertEqual(len(rows), 1)
        self.assertIn("tienda", rows[0]["title"])

    def test_no_choice(self):
        self.assertFalse(
            self.send("No sé si ir al gimnasio o hacer la compra mañana. No lo apuntes.")
        )

    def test_choice_without_hour(self):
        (r,) = self.send("No sé si ir al gimnasio o hacer la compra.")
        self.assertEqual(r["status"], "pending")
        (q,) = self.send("Mejor lo segundo.")
        self.assertEqual(q["id"], r["id"])
        self.assertEqual(q["title"], "Hacer la compra")
        self.assertEqual(q["status"], "draft")
        (u,) = self.send("Deshaz.")
        self.assertEqual(u["status"], "pending")
        self.assertEqual(len(u["details"]["alternatives"]), 2)

    def test_choice_and_ambiguity(self):
        (r,) = self.send("No sé si salir a correr o poner una lavadora mañana a las 9.")
        (q,) = self.send("Mejor la primera.")
        self.assertEqual(q["status"], "pending")
        self.assertIn("21:00", q["details"]["clock_choices"])
        (end,) = self.send("21:00")
        self.assertEqual(end["id"], r["id"])
        self.assertEqual(end["fields"]["time"], ["21:00"])

    def test_two_oclock_options(self):
        (r,) = self.send("Quiero estudiar mañana a las 16:00 o a las 19:00.")
        self.assertEqual(r["status"], "pending")
        (q,) = self.send("Mejor lo segundo.")
        self.assertEqual(q["fields"]["time"], ["19:00"])

    def test_week_and_clock(self):
        (row,) = self.send(
            "Recuérdame fichar a las ocho menos cuarto de la mañana de lunes a viernes."
        )
        self.assertEqual(row["fields"]["time"], ["07:45"])
        self.assertEqual(len(row["fields"]["days"]), 5)
        self.assertIn("miércoles", row["fields"]["days"])

    def test_not_wednesday(self):
        (row,) = self.send(
            "De lunes a viernes salvo el miércoles necesito regar las macetas a las 10:00."
        )
        self.assertEqual(row["fields"]["days"], ["lunes", "martes", "jueves", "viernes"])
        self.assertFalse(row["fields"].get("date"))

    def test_week_across_sunday(self):
        (row,) = self.send("De viernes a lunes tengo que regar las macetas a las 10:00.")
        self.assertEqual(row["fields"]["days"], ["viernes", "sábado", "domingo", "lunes"])

    def test_dateline(self):
        (r,) = self.send("Tengo que estudiar a las 23:50.")
        (q,) = self.send("Mejor media hora después.")
        self.assertEqual(q, r)
        self.assertEqual(self.kind, "clarify")

    def test_shift_range_restore(self):
        (r,) = self.send("Tengo que estudiar de 17:00 a 19:00.")
        (q,) = self.send("Mejor media hora después.")
        self.assertEqual(q["fields"], dict(time=["17:30"], end_time=["19:30"]))
        (u,) = self.send("Deshaz.")
        self.assertEqual(u["fields"], r["fields"])

    def test_shift_scope(self):
        before = self.send(
            "Mañana quiero ir al gimnasio a las 17:00 y pasear al perro a las 20:00."
        )
        self.assertEqual(before, self.send("Media hora más tarde."))
        self.assertEqual(before, self.send("Retrasa la del banco un cuarto de hora."))
        r, q = self.send("La segunda media hora más tarde.")
        self.assertEqual(r, before[0])
        self.assertEqual(q["fields"]["time"], ["20:30"])

    def test_fallback_date(self):
        (r,) = self.send(
            "Mira, si no llueve mañana por la tarde me paso por el huerto a regar las tomateras, si no lo dejo pal viernes."
        )
        self.assertIn("tomateras", r["title"])
        self.assertEqual(r["status"], "pending")
        self.assertEqual(r["details"]["condition"], "si no llueve")
        self.assertEqual(r["details"]["tentative_date"]["text"], "viernes")
        self.assertFalse(r["fields"].get("repeat"))
        (q,) = self.send("Ya ha escampado, ponlo hoy a las 16:00.")
        self.assertEqual(q["status"], "draft")
        self.assertEqual(q["fields"], dict(time=["16:00"], date=["hoy"]))

    def test_negated_and_other(self):
        (r,) = self.send("Si me pasan los datos, tengo que revisar el informe mañana a las 16:00.")
        for text in [
            "Todavía no me han llegado los datos.",
            "Ya tengo los billetes.",
            "¿Ya tengo los datos?",
        ]:
            (q,) = self.send(text)
            self.assertEqual(q, r)
        (q,) = self.send("Ya tengo los datos.")
        self.assertEqual(q["status"], "pending")
        self.assertNotIn("condition", q["details"])

    def test_real_messages(self):
        texts = json.loads((HERE / "dictados.json").read_text(encoding="utf-8"))
        rows = self.send(texts[1])
        new = self.send("Ya tengo los datos, ponlo mañana a las 10:00.")
        self.assertEqual(len(rows), 3)
        self.assertEqual(new[1:], rows[1:])
        self.assertEqual(new[0]["status"], "draft")
        self.assertEqual(new[0]["fields"], dict(date=["mañana"], time=["10:00"]))

    def test_disambiguate_date(self):
        texts = json.loads((HERE / "dictados.json").read_text(encoding="utf-8"))
        rows = self.send(texts[0])
        a, b = self.send("Elijo hacer algo de clase")
        self.assertEqual(a["status"], "pending")
        self.assertEqual(b, rows[1])
        a, b = self.send("Mañana")
        self.assertEqual(a["fields"]["date"], ["mañana"])
        self.assertEqual(a["status"], "draft")
        self.assertEqual(b, rows[1])

    def test_spoken(self):
        a, b = self.send(
            "Oye bro, mañana a las cinco y media de la tarde tengo que darle un repaso a los apuntes y a las siete sacar al perro."
        )
        self.assertEqual([a["fields"]["time"], b["fields"]["time"]], [["17:30"], ["19:00"]])
        self.assertFalse(a["title"].endswith(" y"))

    def test_spoken_repair(self):
        (row,) = self.send(
            "Las pastillas a las ocho y media de la mañana, no, espera, a las ocho y cuarto."
        )
        self.assertEqual(row["fields"]["time"], ["08:15"])

    def test_keep_condition(self):
        (row,) = self.send(
            "Si es posible que cambie el tiempo, tengo que llevar paraguas a las 10:00."
        )
        self.assertEqual(row["status"], "pending")
        self.assertIn("si es posible", norm(row["details"]["condition"]))

    def test_ir_a_la_botica(self):
        self.send("Tengo que ir a la botica a las 17:00.")
        self.assertIn("farmacia", self.reply.lower())

    def test_dates(self):
        first, second = self.send(
            "Pa mañana apúntame ir al banco a las 10:00 y pal viernes recoger la ropa a las 12:00."
        )
        self.assertEqual(first["fields"]["date"], ["mañana"])
        self.assertEqual(second["fields"]["date"], ["el viernes"])

    def test_time_scope(self):
        first, second = self.send(
            "A las nueve de la mañana pon la lavadora y a las diez tender la ropa, pero lo de tender solo si hace sol."
        )
        self.assertEqual(first["fields"]["time"], ["09:00"])
        self.assertEqual(first["status"], "draft")
        self.assertEqual(second["fields"]["time"], ["10:00"])
        self.assertEqual(second["status"], "pending")
        self.assertEqual(second["details"]["condition"], "si hace sol")

    def test_three(self):
        rows = self.send(
            "Tengo que sacar al perro a las 08:00, a las 14:15 y a las 20:00 todos los días."
        )
        self.assertEqual([r["fields"]["time"] for r in rows], [["08:00"], ["14:15"], ["20:00"]])
        self.assertEqual(len({r["id"] for r in rows}), 3)


if __name__ == "__main__":
    unittest.main(verbosity=2)
