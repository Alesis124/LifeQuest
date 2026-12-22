"""Follow-up questions and explicit, reversible personal definitions on Android."""

import re
from assistant10 import clean
from assistant41 import Assistant41, TRIGGER, WEATHER41, activate_clock
from conversation26 import title
from conversation38 import nice
from dialogue8 import RISK
from expressions42 import (
    ACTION,
    AS_IS,
    CANCEL,
    ONCE,
    expand,
    REMEMBER,
    canonical,
    instruction,
    marker,
    meaning_for,
    response_meaning,
    safe,
    same,
    valid,
)
from language40 import definition, key
from planning40 import runtime
from spanish42 import find_gaps, original_plan, repeat_times, rewrite_plan
from text_features import norm

DEFINE = re.compile(
    r'(?:que significa|significado de|define|que quiere decir) [«"“]?([\w -]{2,110})[»"”]?'
)
FORGET = re.compile(
    r'(?:olvida|elimina|borra) (?:la expresion|el significado de|la palabra|el alias) [«"“]?([\w -]{3,62})[»"”]?'
)
VAGUE = {
    "no se",
    "no se que es",
    "lo de siempre",
    "tal vez",
    "de acuerdo",
    "vale",
    "ok",
    "claro",
    "si",
}
EXPLAIN = "Dime solo el significado, sin fechas ni condiciones. Por ejemplo, «estudiar matemáticas» o «mi bicicleta»."


class Assistant42(Assistant41):
    engine_version = 43

    def __init__(self, state, today, analyze):
        super().__init__(state, today, analyze)
        self.expression_prompt = None
        self.gaps = []
        self.replay = None
        previous = self.dialogue.analyze

        def interpret(text):
            if self.replay and "row" in self.replay:
                return repeat_times(
                    text, original_plan(self.replay, self.replay.get("meaning"))
                )
            personal = list(expand(text, self.words))
            p = rewrite_plan(text, previous, personal)
            if not self.replay:
                self.gaps = find_gaps(text, p, personal)
            return repeat_times(text, p)

        self.dialogue.analyze = interpret

    @property
    def words(self):
        return runtime.get()["aliases"]

    def tell(self, answer):
        return self.out("expression", answer)

    def question(self, first, rest=()):
        prompt = {**first, "queue": [], "phase": "ask"}
        for other in rest:
            if (
                key(other["alias"]) == key(first["alias"])
                and other.get("row")
                and first.get("row")
            ):
                prompt.setdefault("same_utterance", []).append(
                    {"row": other["row"], "group": other["group"]}
                )
            else:
                prompt["queue"].append(other)
        self.expression_prompt = prompt
        phrase = prompt["alias"]
        return (
            f"¿Qué quieres decir con «{phrase}»? Puedes explicármelo con tus palabras."
        )

    def define(self, phrase, meaning, prompt=None):
        if (
            prompt
            and prompt.get("original")
            and ACTION.match(norm(phrase))
            and not ACTION.match(norm(meaning))
        ):
            return self.tell(
                "Para esta frase necesito la acción completa. Por ejemplo, «regar mis plantas»."
            )
        if not valid(phrase, meaning):
            return self.tell(
                "Necesito una expresión y un significado más concretos. " + EXPLAIN
            )
        current = meaning_for(self.words, phrase)
        if current and key(current) == key(meaning) and not prompt:
            self.expression_prompt = None
            return self.tell(f"Ya recuerdo que «{phrase}» significa «{current}».")
        self.expression_prompt = {
            **(prompt or {}),
            "phase": "confirm",
            "alias": phrase,
            "meaning": meaning,
            "previous": current,
        }
        label = f"Entiendo «{phrase}» como «{meaning}»."
        if current and key(meaning) != key(current):
            label += (
                f" Antes significaba «{current}». ¿Quieres sustituir ese significado?"
            )
        else:
            label += " ¿Quieres que lo recuerde en este móvil para la próxima vez?"
        if prompt and prompt.get("original"):
            label += " Si prefieres, puedes usarlo solo esta vez."
        return self.tell(label)

    def advance(self, prompt, answer):
        self.expression_prompt = None
        queue = prompt.get("queue", [])
        if queue:
            answer += "\n\n" + self.question(queue[0], queue[1:])
        return answer

    def accept(self, prompt, remember, unchanged=False):
        alias = prompt["alias"]
        meaning = prompt.get("meaning")
        old = same(self.words, alias)
        if not unchanged:
            if not meaning or not valid(alias, meaning):
                return self.tell(EXPLAIN)
            if remember:
                if self.words.get(old) != prompt.get("previous"):
                    self.expression_prompt = None
                    return self.tell(
                        "El significado ha cambiado. Revísalo en Mis expresiones."
                    )
                if old:
                    del self.words[old]
                self.words[alias] = meaning
                runtime.get()["save_words"] = True
        msg = (
            "Mantengo tu expresión original."
            if unchanged
            else f"Recordaré «{alias}» como «{meaning}» en este móvil."
            if remember
            else f"Usaré «{meaning}» solo esta vez."
        )
        original = prompt.get("original")
        if not original:
            return self.tell(self.advance(prompt, msg))
        self.replay = {**prompt, "meaning": None if unchanged else meaning}
        temp = dict(self.words)
        if meaning and not unchanged:
            if old:
                temp.pop(old, None)
            temp[alias] = meaning
        token = runtime.set({**runtime.get(), "aliases": temp})
        try:
            d = self._start_turn(original)
            result = d.add_dictation(original, clean(original))
        finally:
            runtime.reset(token)
            self.replay = None
        if result["kind"] != "add":
            msg += " ¿Qué acción quieres realizar? Puedes incluir la expresión en una frase."
            return self.tell(self.advance(prompt, msg))
        result["remembered"] = msg
        self.expression_prompt = None
        queue = prompt.get("queue") or []
        if queue:
            result["ask_expression"] = self.question(queue[0], queue[1:])
        return result

    def teaching(self, text, n):
        prompt = self.expression_prompt
        action = marker(text)
        if prompt and action in CANCEL:
            return self.tell(
                self.advance(prompt, "De acuerdo. No he guardado esa expresión.")
            )
        if prompt and prompt["phase"] == "confirm":
            if action in REMEMBER or action == "si":
                return self.accept(prompt, True)
            if action in ONCE and prompt.get("original"):
                return self.accept(prompt, False)
        if prompt and action in AS_IS and prompt.get("original"):
            return self.accept(prompt, False, True)
        delete = FORGET.fullmatch(n)
        if delete and "?" not in text and "¿" not in text:
            phrase = canonical(text.strip().rstrip(".!")[slice(*delete.span(1))])
            old = same(self.words, phrase)
            self.expression_prompt = None
            if old:
                del self.words[old]
                runtime.get()["save_words"] = True
                return self.tell(f"He olvidado «{old}». Tus borradores siguen igual.")
            return self.tell("No encuentro esa entrada en Mis expresiones.")
        query = DEFINE.fullmatch(n)
        pair = None if query else instruction(text)
        if pair:
            a, b = pair
            same_prompt = prompt if prompt and key(prompt["alias"]) == key(a) else None
            self.expression_prompt = same_prompt
            return self.define(a, b, same_prompt)
        if query:
            phrase = canonical(text.strip(" ¿?¡!.")[slice(*query.span(1))])
            self.expression_prompt = None
            gloss = definition(phrase, self.words)
            if gloss.startswith("No encuentro") and phrase.startswith("lo de "):
                phrase = phrase[6:]
                gloss = definition(phrase, self.words)
            if gloss.startswith("No encuentro") and safe(phrase):
                return self.tell(
                    f"No encuentro «{phrase}» en el diccionario local. "
                    + self.question({"alias": phrase})
                )
            return self.out("dictionary", gloss)
        if not prompt:
            return
        if action in VAGUE:
            if prompt["phase"] == "confirm":
                return self.tell(
                    "Pulsa «Recordar» para guardar ese significado o «Cancelar» para dejarlo fuera."
                )
            return self.tell(EXPLAIN)
        meaning = response_meaning(text, prompt["alias"])
        explicit = re.match(
            r"^(?:(?:pues|bueno|a ver|vale|no)[, ]+)*(?:quiero decir|significa|me refiero a|me referia a|seria|es|son|se trata de|viene a ser|lo que quiero decir es)\b",
            n,
        )
        if explicit or (
            prompt["phase"] == "ask"
            and valid(prompt["alias"], meaning)
            and (
                ACTION.match(norm(meaning))
                or not prompt.get("original")
                or not ACTION.match(norm(prompt["alias"]))
            )
        ):
            return self.define(prompt["alias"], meaning, prompt)
        if action in REMEMBER | ONCE | AS_IS:
            return self.tell(EXPLAIN)
        if (
            prompt["phase"] == "ask"
            and ACTION.match(n)
            and not re.search(r"\b(?:hoy|manana|a las?|luego|el lunes|ahora)\b|\d", n)
        ):
            return self.tell(EXPLAIN)
        self.expression_prompt = None

    def _handle11(self, text, n):
        ready = self.route == "draft" and not (
            self.pending or self.wait or self.dialogue.waiting
        )
        if ready and not re.search(RISK, n):
            result = self.teaching(text, n)
            if result is not None:
                return result
            resolved = natural_choice(self, text, n)
            if resolved:
                return resolved
        result = super()._handle11(text, n)
        if ready and self.gaps and result.get("kind") in ("add", "no_tasks"):
            result["ask_expression"] = self.question(self.gaps[0], self.gaps[1:])
        return result

    def handle(self, text):
        result = super().handle(text)
        if result["kind"] == "support":
            self.expression_prompt = None
        return result


STOP_WORDS = set(
    "lo la de del el los las un una unos unas por al voy ir a y con quiero hacer me para algo mejor".split()
)


def natural_choice(a, text, n):
    if re.search(
        r'[?¿«»"“”#]|\b(?:no|ni|quizas?|igual|si|puede|cuando|pero|o|tampoco|sin)\b', n
    ):
        return
    m = re.fullmatch(
        r"(?:(?:vale|pues|bueno)[, ]+)*(?:al final (?:voy a |me decido por |prefiero |elijo )?|me (?:quedo|decido) (?:con|por) |prefiero |elijo |mejor (?:lo de )?)(.{3,64})",
        n,
    )
    if not m:
        return
    options = []
    query = set(m[1].split()) - STOP_WORDS
    if not query:
        return
    for row in a.dialogue.active({"pending", "habit"}):
        for option in row["details"].get("alternatives", []):
            label = title({"title": option["text"]})
            words = (
                set(norm(label).split()) | set(norm(option["text"]).split())
            ) - STOP_WORDS
            if query <= words and any(len(w) >= 4 for w in query):
                options.append((row, label))
    if len(options) > 1:
        return a.out(
            "clarify",
            "Esa opción aparece en varios borradores. Indica el nombre completo.",
        )
    if not options:
        return
    row, label = options[0]
    d = a._start17(text)
    row["title"] = label
    row["details"].pop("alternatives")
    activate_clock(row)
    other = bool(row["details"] or len(row["fields"].get("date", [])) > 1)
    row.update(
        status="pending" if other else "draft",
        state="conditional"
        if row["details"].get("condition")
        else "possible"
        if other
        else "firm",
    )
    a._update17(row, {}, d.turn, text)
    row["changes"][-1]["evidence"] = [
        {"field": "selection", "source": [0, len(text)], "text": text}
    ]
    d.focus = row["id"]
    return d.result("edit", "He actualizado la opción del borrador.", [row["id"]])


def choice_text(option):
    v = title({"title": option["text"]})
    return v[:1].lower() + v[1:]


def summarize(result, text):
    if result["kind"] not in ("add", "no_tasks"):
        return
    ids = set(result.get("changed", []))
    group = [
        r
        for r in result.get("items", [])
        if r["id"] in ids and r["status"] not in ("context", "cancelled")
    ]
    p = result.get("analysis") or {}
    ask = result.get("ask_expression")
    if len(group) >= 2 and len(text) > 260:
        sure = [r for r in group if r["status"] in ("draft", "confirmed")]
        open_rows = [r for r in group if r["status"] == "pending"]
        first = next((x for x in open_rows if x["details"].get("condition")), None)
        parts = []
        if not sure and len(open_rows) == len(group):
            if first and first["details"].get("no_fixed_date"):
                parts.append(
                    "Lo primero es "
                    + title(first)[:1].lower()
                    + title(first)[1:]
                    + ". Aún no le has puesto fecha."
                )
            elif first:
                parts.append(
                    "Dejo los planes en el aire. Ninguno tiene un horario confirmado."
                )
            else:
                parts.append(
                    "Aún no has elegido qué hacer. He separado las opciones para que puedas decidir después."
                )
        if sure:
            lines = []
            for row in sure:
                v = nice(row)
                dates = row["fields"].get("date", [])
                iso = result.get("completed_dates", {}).get(str(row["id"]))
                if iso and len(dates) == 1:
                    v = v.replace(
                        dates[0], dates[0] + " (" + iso[8:10] + "/" + iso[5:7] + ")", 1
                    )
                lines.append(v.replace(" · 120 min", " · 2 h"))
            parts.append("Para revisar\n" + "\n".join(lines))
        if open_rows:
            lines = []
            for row in open_rows:
                data = row["details"]
                v = nice(row)
                if data.get("condition") and data.get("no_fixed_date"):
                    v = v.replace(" · sin fecha fija", "").replace(
                        "en cuanto tenga ", "cuando tengas "
                    )
                v = (
                    v.replace(
                        "los demás días (por concretar)", "otros días, por concretar"
                    )
                    .replace(" · o terminar antes ", ", o terminar antes ")
                    .replace(" · no sé si estará ella", " · si está en casa")
                    .replace(" (tentativo)", " (posible)")
                )
                lines.append(v)
            parts.append("Por decidir\n" + "\n".join(lines))
        habits = [r for r in group if r["status"] == "habit"]
        if habits:
            parts.append("Hábitos\n" + "\n".join(nice(r) for r in habits))
        context = [
            r
            for r in result.get("items", [])
            if r["id"] in ids and r["status"] == "context"
        ]
        wake = [
            r
            for r in context
            if re.search(
                r"\b(?:levanto|despierto|despertado|levantarme|despertar)\b",
                norm(r["title"]),
            )
            and r["fields"].get("time")
        ]
        if len(wake) == 2 and not any(r["details"].get("superseded_by") for r in wake):
            exception = [
                r
                for r in wake
                if "hoy" in [norm(str(v)) for v in r["fields"].get("date", [])]
            ]
            if len(exception) == 1:
                normal = next(r for r in wake if r != exception[0])
                parts.append(
                    "Tomo las "
                    + normal["fields"]["time"][0]
                    + " como referencia habitual. Las "
                    + exception[0]["fields"]["time"][0]
                    + " son solo de hoy."
                )
        for block in result.get("answer", "").split("\n\n"):
            if (
                block.startswith(
                    (
                        "¿",
                        "Posible cruce",
                        "He leído el mensaje por partes",
                        "He interpretado ",
                        "Indica el nombre",
                    )
                )
                or "podrían solaparse" in block
            ):
                parts.append(block)
        if p.get("excluded"):
            excluded = list(
                dict.fromkeys(title(x).lower() for x in p["excluded"] if x.get("title"))
            )
            if excluded:
                parts.append(
                    "He dejado fuera "
                    + ", ".join(excluded[:5])
                    + ("." if len(excluded) <= 5 else " y otras actividades.")
                )
        if not ask:
            follow = next(
                (
                    r
                    for r in open_rows
                    if len(r["details"].get("alternatives") or []) >= 2
                ),
                None,
            )
            if first and not isinstance(first["details"].get("condition"), str):
                first = None
            if first and TRIGGER.fullmatch(clean(first["details"]["condition"])):
                obj = TRIGGER.fullmatch(clean(first["details"]["condition"]))[1]
                raw = first["details"]["condition"][-len(obj) :]
                parts.append(
                    f"Cuando los tengas, dime «Ya tengo {raw}» y después indícame cuándo te viene bien."
                    if raw.startswith("los ")
                    else f"Puedes avisarme con «Ya tengo {raw}» cuando esté disponible."
                )
            elif (
                first
                and clean(first["details"]["condition"]) in WEATHER41["ya ha escampado"]
            ):
                parts.append(
                    "Si deja de llover, puedes decir «Ya ha escampado». Seguirás decidiendo si vas."
                )
            elif follow:
                x, y = follow["details"]["alternatives"][:2]
                parts.append(
                    f"Para el borrador #{follow['id']}, ¿prefieres {choice_text(x)} o {choice_text(y)}? Puedes contestar «Prefiero {choice_text(y)}»."
                )
        if parts:
            result["answer"] = "\n\n".join(x.strip() for x in parts if x)
    for row in group:
        alt = row["details"].get("tentative_date") or {}
        if alt.get("fallback_if") and alt.get("text"):
            for label in ("tentativo", "posible"):
                result["answer"] = result["answer"].replace(
                    " · " + alt["text"] + " (" + label + ")",
                    ". "
                    + alt["fallback_if"].replace(" me ", " te ").capitalize()
                    + ", queda como alternativa "
                    + alt["text"]
                    + ".",
                    1,
                )
    if result.get("remembered"):
        result["answer"] = result["remembered"] + "\n\n" + result["answer"]
    if ask:
        result["answer"] = (result["answer"] + "\n\n" if group else "") + ask
