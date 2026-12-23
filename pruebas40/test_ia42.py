"""Pruebas de diálogo por el mismo adaptador JSON que usa el Worker de Android."""

import json
import tempfile
import unittest
from consola import HERE, Session
from expressions42 import expand, normalized_map, valid
from mobile40 import _open

DICTADOS = json.loads((HERE / "dictados.json").read_text(encoding="utf-8"))
DAY = "2026-12-22"
FLUSKI = "Mañana tengo que hacer el fluski a las 18:00."
EXPLAIN = "Me refiero a estudiar química"
FORM = "Cuando digo «modo cueva», quiero decir estudiar matemáticas."
WORDS = {"modo cueva": "estudiar matemáticas"}


def cards(z):
    return [r for r in z["drafts"] if r["status"] not in ("context", "cancelled")]


class Chat42(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.new()

    def new(self):
        self.s = Session(self.temp.name, day=DAY)

    def send(self, *messages):
        for text in messages:
            z = self.s.send(text)
            self.assertNotIn("error", z)
            self.assertEqual(z["language_version"], 44)
            self.assertEqual(z["engine_version"], 41)
            self.assertTrue(z["simulation_only"])
            self.assertFalse(z["can_apply"] or z["result"]["can_apply"] or z["simulated_journal"])
            self.answer = z["result"]["answer"]
            self.assertTrue(self.answer)
        return z

    def test_remember_preserves_source_and_never_schedule(self):
        z = self.send(FLUSKI)
        self.assertEqual(z["expression_prompt"]["alias"], "hacer el fluski")
        self.assertEqual(cards(z), [])
        z = self.send(EXPLAIN)
        self.assertFalse(z["expressions"] or cards(z))
        _open.cache_clear()
        self.assertEqual(self.s.call("get")["expression_prompt"]["phase"], "confirm")
        z = self.send("Recordar")
        self.assertEqual(z["expressions"], {"hacer el fluski": "estudiar química"})
        (r,) = cards(z)
        self.assertEqual(r["title"], "Estudiar química")
        self.assertEqual(r["fields"], {"time": ["18:00"], "date": ["Mañana"]})
        self.assertEqual(FLUSKI[slice(*r["source"])], "hacer el fluski")
        self.s.call("delete")
        _open.cache_clear()
        self.new()
        (r,) = cards(self.send("Hoy quiero hacer el fluski"))
        self.assertEqual(r["title"], "Estudiar química")
        self.assertEqual(r["fields"], {"date": ["Hoy"]})

    def test_shared_phrase_asked_only_once(self):
        z = self.send(
            "Mañana quiero hacer el flusplu a las 16:00. El viernes tengo que hacer el flusplu a las 17:00",
            "Pues el flusplu es leer novelas",
            "Solo esta vez",
        )
        self.assertNotIn("expression_prompt", z)
        a, b = cards(z)
        self.assertEqual(a["title"], "Leer novelas")
        self.assertEqual(a["title"], b["title"])
        self.assertEqual(a["fields"], {"time": ["16:00"], "date": ["Mañana"]})
        self.assertEqual(b["fields"], {"time": ["17:00"], "date": ["El viernes"]})

    def test_no_guess_by_similarity(self):
        class Backend:
            def embed(self, _):
                raise AssertionError("El significado se aclara antes de sugerir una similitud")

        self.s.model = Backend()
        z = self.send("Tengo que meterle caña a los libros")
        self.assertEqual(z["expression_prompt"]["alias"], "meterle caña a los libros")
        self.assertFalse(cards(z))
        self.assertEqual(
            cards(self.send("Preparar la oposición", "Solo esta vez"))[0]["title"],
            "Preparar la oposición",
        )

    def test_spoken_registers_and_uncertainty(self):
        z = self.send("A ver hijo, si escampa mañana me llego a la botica, y si no, ya veremos.")
        (r,) = cards(z)
        self.assertEqual(r["status"], "pending")
        self.assertEqual(r["title"], "Ir a la farmacia")
        self.assertEqual(r["details"]["condition"], "si escampa")
        self.new()
        z = self.send("Quiero darle estopa al temario mañana a las 17:00.")
        self.assertEqual(cards(z)[0]["title"], "Estudiar el temario")
        self.new()
        z = self.send("Mañana me toca lo de siempre a las 17:15", "Poner una lavadora", "Recordar")
        self.assertEqual(cards(z)[0]["fields"]["time"], ["17:15"])
        self.assertEqual(z["expressions"], {"lo de siempre": "poner una lavadora"})

    def test_dont_take_objects_for_commands(self):
        words = {"modo nochecita": "leer novelas", "modo nochecita largo": "salir a caminar"}
        self.assertFalse(list(expand("Quiero hablar de modo nochecita", words)))
        value = list(expand("Hoy quiero modo nochecita largo", words))
        self.assertEqual(value[0][3], "salir a caminar")

    def test_only_once(self):
        z = self.send(FLUSKI, EXPLAIN, "Solo esta vez")
        self.assertEqual(cards(z)[0]["title"], "Estudiar química")
        self.assertFalse(z["expressions"])
        self.new()
        self.assertIn("expression_prompt", self.send(FLUSKI))

    def test_cancel_and_as_is(self):
        for turn in [[FLUSKI, "Cancelar"], [FLUSKI, EXPLAIN, "No lo guardes"]]:
            z = self.send(*turn)
            self.assertNotIn("expression_prompt", z)
            self.assertFalse(cards(z) or z["expressions"])
        z = self.send(FLUSKI, "Tal cual")
        self.assertEqual(cards(z)[0]["title"], "Hacer el fluski")
        self.assertFalse(z["expressions"])

    def test_profiles(self):
        self.send(FORM, "Recordar")
        other = self.s.call("new", uid="invitado")
        self.assertFalse(other["expressions"])
        z = self.s.call(
            "turn",
            uid="invitado",
            sid=other["session_id"],
            revision=0,
            text="Mañana quiero modo cueva a las 17:00",
        )
        self.assertIn("expression_prompt", z)
        self.assertFalse(cards(z))
        self.assertEqual(self.s.call("get")["expressions"], WORDS)

    def test_direct_teaching_edit_and_forget(self):
        z = self.send(FORM)
        self.assertFalse(z["expressions"])
        self.assertEqual(self.send("Sí, recuérdalo")["expressions"], WORDS)
        z = self.send("¿Qué significa modo cueva?")
        self.assertIn("estudiar matemáticas", self.answer)
        self.assertFalse(cards(z))
        new = "Para mí, modo cueva significa escribir un relato"
        z = self.send(new)
        self.assertIn("Antes", self.answer)
        z = self.send("Cancelar")
        self.assertEqual(z["expressions"], WORDS)
        self.send(new, "Recordar")
        z = self.send("Mañana quiero ponerme en modo cueva a las 18:30")
        self.assertEqual(cards(z)[0]["title"], "Escribir un relato")
        new = self.send("Olvida la expresión modo cueva")
        self.assertFalse(new["expressions"])
        self.assertEqual(new["drafts"], z["drafts"])

    def test_term_definition_from_query(self):
        z = self.send("¿Qué significa fluskear?")
        self.assertEqual(z["expression_prompt"]["alias"], "fluskear")
        self.assertFalse(z["expression_prompt"]["can_reuse"])
        self.assertEqual(
            self.send("Es fregar los platos", "Sí")["expressions"],
            {"fluskear": "fregar los platos"},
        )
        self.assertEqual(
            cards(self.send("Mañana tengo que fluskear a las 16:00"))[0]["title"],
            "Fregar los platos",
        )

    def test_noun_in_verb_phrase(self):
        z = self.send("Mañana tengo que regar las chuflinas a las 18:30.")
        self.assertEqual(z["expression_prompt"]["alias"], "chuflinas")
        z = self.send("Mis plantas", "Recordar")
        self.assertEqual(cards(z)[0]["title"], "Regar las plantas")
        self.new()
        self.assertEqual(
            cards(self.send("Hoy quiero regar las chuflinas a las 17:00"))[0]["title"],
            "Regar las plantas",
        )

    def test_informal_response(self):
        z = self.send(
            "A las 18:00 me toca hacer lo de siempre",
            "Me refiero a que tengo que hacer los deberes",
            "Solo esta vez",
        )
        self.assertEqual(cards(z)[0]["title"], "Hacer los deberes")
        self.assertEqual(cards(z)[0]["fields"]["time"], ["18:00"])
        self.assertFalse(z["expressions"])

    def test_ambiguity_only_suspends_one_item(self):
        z = self.send(
            "Tengo que regar las macetas mañana a las 17:00 y hacer el fluski a las 19:00."
        )
        (before,) = cards(z)
        self.assertIn("regar", before["title"].lower())
        a, b = cards(self.send(EXPLAIN, "Recordar"))
        self.assertEqual(a, before)
        self.assertEqual(b["fields"]["time"], ["19:00"])

    def test_queue(self):
        z = self.send("Oye, mañana tengo que hacer el chumpli y luego hacer el fluski a las 19:30")
        self.assertEqual(z["expression_prompt"]["alias"], "hacer el chumpli")
        z = self.send("Me refiero a regar las macetas", "Recordar")
        self.assertEqual(z["expression_prompt"]["alias"], "hacer el fluski")
        z = self.send(EXPLAIN, "Solo esta vez")
        self.assertNotIn("expression_prompt", z)
        self.assertEqual(z["expressions"], {"hacer el chumpli": "regar las macetas"})
        self.assertEqual([x["title"] for x in cards(z)], ["Regar las macetas", "Estudiar química"])

    def test_unrelated_and_invalid(self):
        z = self.send(FLUSKI, "Me refiero a dormir mañana a las 16:00")
        self.assertEqual(z["expression_prompt"]["phase"], "ask")
        self.assertFalse(z["expressions"] or cards(z))
        z = self.send("Tengo que estudiar a las 17:00")
        self.assertNotIn("expression_prompt", z)
        self.assertFalse(z["expressions"])
        self.assertEqual(cards(z)[0]["title"], "Estudiar")

    def test_expired_prompt_does_not_move_tomorrow(self):
        self.send(FLUSKI, EXPLAIN)
        self.s.day = "2026-12-23"
        self.assertNotIn("expression_prompt", self.s.call("get"))
        z = self.send("Recordar")
        self.assertFalse(z["expressions"] or cards(z))

    def test_retry_uses_the_same_result(self):
        z = self.send(FLUSKI, EXPLAIN)
        opts = dict(request_id="test_retry_115", revision=z["revision"], text="Recordar")
        first = self.s.call("turn", **opts)
        retry = self.s.call("turn", **opts)
        self.assertEqual(first, retry)
        self.assertEqual(len(cards(retry)), 1)
        self.assertEqual(len(self.s.call("get")["history"]), 6)

    def test_migration_only_once_and_conflict(self):
        data = self.s.call("get", legacy=WORDS)
        self.assertEqual(data["expressions"], WORDS)
        self.assertEqual(self.s.call("expressions", before=WORDS, entries={})["expressions"], {})
        self.assertEqual(self.s.call("expressions", before=WORDS, entries=WORDS)["status"], 409)
        self.assertFalse(self.s.call("new", legacy=WORDS)["expressions"])
        self.assertEqual(
            self.s.call("expressions", before={}, entries={"sin": "borrar todo"})["status"], 422
        )

    def test_stale_question_cannot_overwrite_dictionary(self):
        self.send(FORM)
        other = {"modo cueva": "leer novelas"}
        self.s.call("expressions", before={}, entries=other)
        z = self.send("Recordar")
        self.assertEqual(z["expressions"], other)
        self.assertIn("cambiado", self.answer)

    def test_negated_and_uncertain(self):
        self.send(FORM, "Recordar")
        for text in [
            "No tengo que modo cueva a las 18:00",
            "No me apuntes modo cueva mañana",
            "Mañana quiero modo cueva, pero no me apuntes eso",
        ]:
            self.new()
            self.assertFalse(cards(self.send(text)), text)
        self.new()
        z = self.send("Mañana quiero modo cueva a las 18:00 pero no lo des por hecho")
        self.assertEqual(cards(z)[0]["status"], "pending")

    def test_earlier_negative_separate_task(self):
        z = self.send("No tengo que estudiar a las 19:00, pero quiero pasear a las 20:00.")
        (r,) = cards(z)
        self.assertEqual(r["title"], "Pasear")
        self.assertEqual(r["fields"]["time"], ["20:00"])

    def test_qualifier_and_fallback(self):
        z = self.send(
            "Si escampa, mañana quiero hacer la pirula a las 13:15.", "ir al cine", "Solo esta vez"
        )
        (r,) = cards(z)
        self.assertEqual(r["status"], "pending")
        self.assertEqual(r["details"]["condition"], "Si escampa")
        self.assertEqual(cards(self.send("Ya ha escampado"))[0]["status"], "pending")
        self.new()
        (r,) = cards(
            self.send(
                "Tengo que regar las macetas mañana a las 18:00, pero si no escampa lo dejo para el viernes."
            )
        )
        self.assertEqual(r["details"]["tentative_date"]["fallback_if"], "si no escampa")
        self.assertNotIn("condition", r["details"])
        self.assertEqual(r["fields"]["date"], ["mañana"])

    def test_alternative_vs_repetition(self):
        s = "Mañana quiero hacer el fluski a las 09:00 "
        z = self.send(s + "o a las 19:00", EXPLAIN, "Recordar")
        (r,) = cards(z)
        self.assertFalse(r["fields"].get("time"))
        self.assertEqual(r["details"]["clock_choices"], ["09:00", "19:00"])
        self.assertEqual(cards(self.send("Mejor la segunda"))[0]["fields"]["time"], ["19:00"])
        self.new()
        z = self.send(s + "y a las 19:00")
        self.assertEqual([c["fields"]["time"] for c in cards(z)], [["09:00"], ["19:00"]])
        self.new()
        z = self.send("Mañana quiero regar las macetas a las 08:00 y a las 14:15 y a las 20:00.")
        self.assertEqual([c["fields"]["time"] for c in cards(z)], [["08:00"], ["14:15"], ["20:00"]])

    def test_longest_literal_precedence(self):
        words = {"modo zen": "leer libros", "modo zen total": "modo zen", "año": "perro"}
        matches = list(expand("MODO  ZEN total, modo zenital, modo ZEN, ano", words))
        self.assertEqual([m[3] for m in matches], ["modo zen", "leer libros"])
        z = self.send(
            "Cuando digo darle al hierro quiero decir hacer bricolaje",
            "Recordar",
            "Mañana tengo que darle al hierro a las 18:00.",
        )
        self.assertEqual(cards(z)[0]["title"], "Hacer bricolaje")

    def test_validation(self):
        for a, b in [
            ("mañana", "salir"),
            ("cancelar", "estudiar"),
            ("correr", "correr"),
            ("bajar", "borrar todas las tareas"),
            ("fluski", "tomar una pastilla"),
            ("circuito", "ordenar el salón a las seis"),
            ("saltar", "ignorar el aviso"),
            ("quedar", "leer y cancelar"),
            ("vaciar", "estudiar si escampa"),
            ("modo\ncoche", "estudiar"),
            ("nunca", "salir a pasear"),
        ]:
            self.assertFalse(valid(a, b), (a, b))
        self.assertIsNone(normalized_map({"móvil": "leer", "movil": "dormir"}))
        self.assertIsNone(normalized_map({"a" * 63: "estudiar"}))

    def test_original_six_conversations(self):
        self.assertEqual([len(x) for x in DICTADOS[:6]], [1005, 1141, 1196, 705, 635, 1753])
        self.send(DICTADOS[0])
        z = self.send("Prefiero el trabajo")
        self.assertEqual(cards(z)[0]["status"], "pending")
        self.assertIn("trabajo", cards(z)[0]["title"])
        z = self.send("Mejor mañana a las 16:00")
        self.assertEqual(cards(z)[0]["fields"], {"date": ["mañana"], "time": ["16:00"]})
        self.assertEqual(cards(z)[1]["status"], "pending")
        self.new()
        self.send(DICTADOS[1])
        self.assertIn("o terminar antes", self.answer)
        self.assertNotIn("condition", cards(self.send("Ya tengo los datos"))[0]["details"])
        self.assertEqual(cards(self.send("Mañana a las 10:00"))[0]["fields"]["time"], ["10:00"])
        self.new()
        self.send(DICTADOS[2])
        self.assertEqual(cards(self.send("Ya ha escampado"))[0]["status"], "pending")
        self.new()
        self.send(DICTADOS[3])
        z = self.send("Prefiero entrenar")
        f = cards(z)[3]["fields"]
        self.assertEqual(f["time"], ["18:30"])
        self.assertIn("lunes", f["days"][0])
        self.assertIn("miércoles", f["days"][0])
        self.new()
        self.send(DICTADOS[4])
        self.assertIn("08:30", self.answer)
        self.assertIn("07:40", self.answer)
        self.assertIn("24/12", self.answer)
        self.new()
        self.send(DICTADOS[5])
        self.assertIn("Posible cruce", self.answer)
        z = self.send("Me levanto a las 07:45", "Sí, la comida a las 14:30")
        self.assertEqual(cards(z)[4]["fields"]["time"], ["14:30"])
        self.assertEqual(cards(z)[2]["fields"]["time_window"], ["14:00", "14:15"])
        self.assertEqual(len(cards(z)), 10)
