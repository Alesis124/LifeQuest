"""Spanish dictation repairs on top of the local model and the existing safety dialogue."""

from assistant38 import Assistant38
from dictation39 import refine


class Assistant39(Assistant38):
    engine_version = 39

    def __init__(self, state, today, analyze):
        super().__init__(state, today, analyze)
        previous = self.dialogue.analyze
        self.dialogue.analyze = lambda text: refine(text, previous(text))

    def _handle11(self, text, n):
        # A first, explicit request about a physical object ("cambiar las
        # sábanas") is not a request to edit an existing task. Never claim
        # a draft, reference, confirmation or catalogue instruction here.
        import re

        from dialogue8 import RISK
        from dictation39 import INTENT, parse_clause, scope
        from scoped import fold_offsets

        d = self.dialogue
        # A colloquial greeting can sound like an explanatory question.
        # Require a separate, affirmative planning clause after it.
        if (
            self.route == "draft"
            and not (self.pending or self.wait or d.waiting or d.items)
            and not re.search(RISK, n)
            and re.match(r"^¿?que (?:pasa|tal)[,!?.]", n)
            and not re.search(
                r'[#«»"“”]|\b(?:que pasaria|debo hacer|ejemplo|borrar|cancela|confirma|cambia|elimina)\b',
                n,
            )
        ):
            folded = fold_offsets(text)
            if "?" not in folded[14:] and any(
                parse_clause(text, folded[a:b], a) for a, b in scope(folded)
            ):
                self._start_turn(text)
                return d.add_dictation(text, n, False)
        if (
            self.route == "draft"
            and not (self.pending or self.wait or d.waiting)
            and not re.search(RISK, n)
            and not re.search(r'[«»"“”#]|\b(?:no|ejemplo|ignora|descarta)\b', n)
        ):
            stamp = re.search(
                r"\b(?:a las?|sobre las?|para las?)\s+(\d{1,2}):(\d{2})\b", n
            )
            if stamp and (int(stamp[1]) >= 24 or int(stamp[2]) >= 60):
                return self.out(
                    "clarify",
                    "Esa hora queda fuera del reloj de 24 horas. ¿Qué hora querías indicar?",
                )
        if (
            self.route == "draft"
            and not (
                self.pending or self.wait or d.waiting or d.items or self.base["quests"]
            )
            and not re.search(RISK, n)
            and not re.search(
                r'[#¿?«»"“”]|\b(?:tarea|borrador|cita anterior|anterior|horario|alarma|hora|recordatorio|agenda|quitala|anulala|cancelar|borrar|mover|eliminar|editar|modificar|confirma|guardada|primera|segunda|ultima|cambiar de|cambiar la fecha)\b',
                n,
            )
        ):
            folded = fold_offsets(text)
            parts = list(scope(folded)) if len(text) < 240 else []
            if len(parts) == 1 and INTENT.search(folded):
                a, b = parts[0]
                row = parse_clause(text, folded[a:b], a)
                if (
                    row
                    and row["fields"].get("time")
                    and re.search(
                        r"\b(?:apunta(?:me)?|anota(?:me)?|recu[e]rdame|necesito|tengo que|me toca|apuntarme|anotarme|recordarme)\b",
                        folded[: row["source"][0]],
                    )
                    and (
                        re.match(
                            r"(?:cambiar|quitar|poner|reponer|arreglar|sustituir) (?:los|las|un|una|el|la) \w+",
                            fold_offsets(row["title"]),
                        )
                        or re.search(
                            r"\b(?:apunta|anota),|(?:que )?no se te olvide (?:apuntarme|anotarme|recordarme)\b",
                            folded,
                        )
                    )
                ):
                    self._start_turn(text)
                    return d.add_dictation(text, n, True)
        return super()._handle11(text, n)
