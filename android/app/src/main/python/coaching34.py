"""Bounded conversational support and tolerant follow-up routing.

This is not a generative model or a mental-health classifier. It handles a small
set of clear first-person expressions and read-only questions over the active
conversation draft. It never mutates tasks.
"""
from __future__ import annotations
import re
from text_features import norm
from coaching33 import answer as previous_answer
from coaching32 import answer as contextual_answer

ACTION_CUE = re.compile(
    r"\b(?:tengo que|tenia que|tendria que|debo|deberia|me toca|voy a|necesito|apuntame|anotame|recuerdame)\b|"
    r"(?<!no )\bquiero\s+(?:hacer|ir|estudiar|revisar|enviar|llamar|organizar|preparar|poner|llevar|recoger|terminar|empezar)\b"
)
MOODS = [
    ("overload", re.compile(r"\b(?:estoy|me siento)\s+(?:(?:super|muy|bastante|un poco|literalmente)\s+)?(?:saturad[oa]|desbordad[oa]|agobiad[oa]|abrumad[oa]|bloquead[oa]|perdid[oa])\b|\btengo la cabeza hecha un lio\b|\bestoy hasta arriba\b|\bme supera todo\b")),
    ("tired", re.compile(r"\b(?:estoy|me siento)\s+(?:(?:super|muy|bastante|un poco|literalmente)\s+)?(?:cansad[oa]|agotad[oa]|reventad[oa]|hech[oa] polvo|sin energia)\b|\bno tengo (?:nada de )?energia\b|\bme da una pereza (?:increible|enorme|tremenda)\b|\bestoy en modo cero ganas\b|\bno me apetece hacer absolutamente nada\b|\bno tengo ganas de (?:hacer nada|planificar)\b|\bno quiero planificar(?: nada)?\b")),
    ("low", re.compile(r"\b(?:estoy|me siento)\s+(?:(?:super|muy|bastante|un poco)\s+)?(?:triste|desanimad[oa]|desmotivad[oa]|fatal)\b|\bme siento fatal con todo\b|\bhoy estoy de bajon\b")),
    ("uncertain", re.compile(r"\b(?:estoy|me siento)\s+(?:(?:super|muy|bastante|un poco)\s+)?indecis[oa]\b|\bno se (?:ni )?(?:que hacer|por donde (?:empezar|tirar)|ni que decirte)\b|\bno tengo claro que hacer\b|\btengo much[oa]s dudas\b|\bno se ni por donde empezar\b")),

    ("positive", re.compile(r"\b(?:estoy|me siento)\s+(?:(?:super|muy|bastante)\s+)?(?:content[oa]|animad[oa]|motiv(ad[oa]|ad[oa]))\b|\btengo ganas de avanzar\b|\bestoy con ganas de ponerme\b")),
]

# Exact short-turn paraphrases. Typos are normalized only in this bounded query
# path, never in task titles or user-provided activity text.
ALIASES = {
    "recap": [r"que hemos dicho", r"que hemos hablado", r"que te he contado", r"que te dije", r"resumeme(?: todo|lo)?", r"hazme un resumen", r"ponme al dia", r"que llevamos", r"que llevamos hasta ahora", r"que hemos visto", r"resumeme la conversacion"],
    "pending": [r"que me queda(?: por decidir)?", r"que queda(?: por decidir)?", r"que falta", r"que tengo pendiente", r"que tengo por decidir", r"que esta por decidir", r"que sigue en el aire", r"que queda en el aire", r"que no esta decidido", r"que esta pendiente"],
    "conditions": [r"de que depende(?: todo| lo pendiente| la tarea| cada cosa)?", r"que depende de que", r"que tiene que pasar", r"que condicion(?:es)? faltan", r"que falta para confirmar"],
    "firm": [r"que tengo claro", r"que esta claro", r"que es seguro", r"que esta confirmado", r"que tareas tengo claras", r"que tareas estan claras", r"que esta decidido", r"que ya esta claro", r"que hemos confirmado"],
    "advice": [r"por donde empiezo", r"que hago primero", r"que me recomiendas(?: hacer)?", r"que priorizo", r"cual (?:es|seria) el primer paso", r"que seria lo primero", r"que deberia priorizar", r"que hago ahora"],
    "plan": [r"organizame(?:lo| las tareas| el dia| la rutina)?", r"ordenamelo(?: por horas)?", r"ordename (?:el dia|las tareas)", r"hazme (?:un plan|un horario)", r"ponme en orden", r"pon las tareas en orden", r"ordena las tareas", r"organiza mi dia", r"como organizo(?: mi dia| las tareas| todo)?"],
    "context": [r"que recuerdas de mi rutina", r"que recuerdas de mi horario", r"que sabes de mis horarios", r"cual es mi hora habitual", r"a que hora suelo levantarme", r"a que hora suelo despertarme", r"que te conte de mi horario"],
    "overlap": [r"se pisan los horarios", r"que horarios se pisan", r"se pisan las tareas", r"se solapan las tareas", r"se cruzan los horarios", r"hay algun conflicto(?: de horarios)?", r"hay algun solapamiento", r"que horarios coinciden", r"coinciden las tareas", r"que se solapa", r"que tareas se pisan", r"hay solapamientos"],
    "change": [r"he cambiado de idea", r"he cambiado de opinion", r"me lo he pensado mejor", r"ya no lo tengo claro", r"quiero cambiar de opinion"],
}


def _short_query(text: str) -> str | None:
    if not isinstance(text, str) or len(text) > 140 or "#" in text:
        return None
    n = re.sub(r"\s+", " ", norm(text).strip(" ¿?¡!. ,"))
    n = re.sub(r"\b(?:q|k)\b", "que", n)
    typo = {
        "pendiete": "pendiente", "pendietes": "pendientes",
        "recomiedas": "recomiendas", "recominedas": "recomiendas",
        "organizmelo": "organizame",
        "organizame": "organizame", "por donde empiezo": "por donde empiezo",
    }
    for wrong, right in typo.items():
        n = re.sub(r"\b" + re.escape(wrong) + r"\b", right, n)
    n = re.sub(r"^(?:(?:vale|bueno|oye|mira|pues|a ver)\s+)+", "", n)
    return n


def query(text: str) -> str | None:
    n = _short_query(text)
    if not n:
        return None
    for kind, patterns in ALIASES.items():
        if any(re.fullmatch(p, n) for p in patterns):
            return kind
    return None


def feeling(text: str) -> str | None:
    if not isinstance(text, str) or len(text) > 220:
        return None
    n = re.sub(r"\s+", " ", norm(text).strip(" ¿?¡!. ,"))
    if not n or ACTION_CUE.search(n):
        return None
    # Do not intercept messages that contain a concrete planning instruction or
    # obligation. Let the task parser retain those activities and their context.
    for kind, pattern in MOODS:
        for match in pattern.finditer(n):
            negated = re.search(r"\bno\s+(?:estoy|me siento)\b", n)
            # "No estoy cansado" and "no me siento triste" negate the state;
            # skip only that occurrence, not a later positive clause.
            if negated and match.start() <= negated.end():
                continue
            return kind
    if re.search(r"\bno se ni que decirte\b", n):
        return "uncertain"
    return None


def _emotional_reply(assistant, kind: str) -> str:
    active = assistant.dialogue.active()
    has_pending = any(r.get("status") == "pending" for r in active)
    has_draft = any(r.get("status") in ("draft", "confirmed") for r in active)
    if kind == "overload":
        intro = "Parece que hoy tienes demasiadas cosas en la cabeza. No hace falta resolverlas todas ahora ni convertir cada idea en una obligación."
    elif kind == "tired":
        intro = "Si hoy tienes poca energía, podemos bajar el ritmo y dejar la planificación en pausa. No voy a empujarte a llenar el día de tareas."
    elif kind == "low":
        intro = "Siento que hoy te estés encontrando así. Podemos dejar la planificación en pausa; no tienes que justificarlo."
    elif kind == "positive":
        intro = "Me alegra que tengas ganas de avanzar. Podemos aprovecharlas eligiendo algo concreto, sin llenar el día de obligaciones."
    else:
        intro = "Si hoy estás indeciso, podemos empezar por separar lo que sabes seguro de lo que sigue en el aire. No hace falta decidirlo todo de golpe."
    if has_pending:
        from conversation26 import title, detail
        row = next(r for r in active if r.get("status") == "pending")
        condition = detail(row).get("condition", "")
        if isinstance(condition, dict):
            condition = condition.get("text", "")
        if condition:
            context = "La parte que sigue en el aire es «" + title(row).lower() + "», porque depende de «" + str(condition) + "»."
        else:
            context = "«" + title(row).lower() + "» sigue como posibilidad, no como compromiso."
        return intro + " " + context + " Podemos elegir un paso manejable sin resolverlo todo. ¿Quieres que aclaremos solo ese punto o prefieres dejarlo para otro momento? No he confirmado ni cambiado nada."
    if has_draft:
        from conversation26 import title
        row = next(r for r in active if r.get("status") in ("draft", "confirmed"))
        return intro + " Ya tienes «" + title(row).lower() + "» como propuesta; no hace falta añadir más hoy. ¿La dejamos así por ahora? No he confirmado ni cambiado nada."
    return intro + " ¿Te apetece contarme qué te preocupa o prefieres dejarlo aquí por ahora? No he creado ninguna tarea."


def answer(assistant, text):
    # A quoted expression of indecision may be a dictionary question.
    if re.match(r"^\s*¿?(?:que significa|significado de|define|que quiere decir)\s", norm(text)):
        return None
    k = query(text)
    if k:
        canonical = {
            "recap": "¿Qué hemos hablado?",
            "pending": "¿Qué tengo pendiente de decidir?",
            "conditions": "¿Qué condiciones faltan?",
            "firm": "¿Cuáles son las tareas claras?",
            "advice": "¿Qué hago para empezar?",
            "plan": "Ordéname las tareas por horas",
            "context": "¿Qué recuerdas de mis horarios?",
            "overlap": "¿Se solapan los horarios?",
            "change": "He cambiado de opinión",
        }[k]
        if k == "overlap":
            return previous_answer(assistant, canonical)
        if k == "change":
            from coaching31 import answer as contextual_previous
            return contextual_previous(assistant, canonical)
        return contextual_answer(assistant, canonical)
    mood = feeling(text)
    if mood:
        return _emotional_reply(assistant, mood)
    return previous_answer(assistant, text)
