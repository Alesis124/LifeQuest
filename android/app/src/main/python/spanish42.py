"""Spoken Spanish, scope and dates. Evidence points into the untouched dictation."""

import re
from copy import deepcopy
from discourse_dev import evidence, remove_field
from expressions42 import ACTION, canonical, expand, known, safe, spans
from language40 import GLOSS, PHRASES, key
from expressions42 import PhraseIndex
from frases43 import TAREAS
from language_pack import GIROS
import language_pack
from planning40 import GROUPS, remap, runtime
from scoped import fold_offsets
from spanish41 import DATE, HH, IF, assign, move, rewrite
from text_features import norm

LOCAL = {}


def add(phrases, value):
    for phrase in phrases.split("|"):
        LOCAL[phrase] = value


add("darle mandanga a los apuntes|pegar un repaso a los apuntes", "repasar los apuntes")
add("ponerme con mates|empollar mates|chapar mates", "estudiar matemáticas")
add("empollar para el examen", "estudiar para el examen")
add("ponerme con el tfg|darle al tfg", "trabajar en el TFG")
add("hacer los deberes del insti", "hacer los deberes del instituto")
add("repasar mates", "repasar matemáticas")
add("empollar el temario", "estudiar el temario")
add("darle al hierro|darle a los hierros", "entrenar con pesas")
add("tirar pal gym|ir al gimn", "ir al gimnasio")
add("hacer unos largos", "nadar")
add("preparar la cenita|hacer de cenar", "preparar la cena")
add("hacer la comida|poner el papeo", "preparar la comida")
add("pillar pan|pillar el pan|ir por el pan|bajar a por el pan", "comprar pan")
add("hacer mandaos", "hacer recados")
add("hacer un mandadillo|hacer un mandao|hacer un mandaillo", "hacer un recado")
add("pasarme por la botica|bajar a la botica|llegarme a la botica", "ir a la farmacia")
add("me llego a la botica", "voy a la farmacia")
add("ir a por las medicinas a la botica", "recoger las medicinas en la farmacia")
add(
    "echarles un agua a los tiestos|echar un agua a los tiestos|dar un agua a los tiestos|darle un agua a los tiestos|darles un agua a las macetas",
    "regar las macetas",
)
add("echarles un agua a las matas|echarles un agua a las plantas", "regar las plantas")
add(
    "darle un agua al huerto|echarle un agua al huerto|echar un agua al huerto|dar un riego al huerto",
    "regar el huerto",
)
add(
    "echar un riego a las tomateras|echarles un agua a los tomates|darles un agua a los tomates",
    "regar las tomateras",
)
add("dar una vuelta por el huerto", "pasar por el huerto")
add("darle un agua al carro", "lavar el coche")
add("quitar los platos de la mesa", "recoger la mesa")
add("darle un meneo al cuarto", "ordenar el cuarto")
add("darle un meneo a la casa", "limpiar la casa")
add("pasar la escoba", "barrer")
add("recoger la habitación", "ordenar la habitación")
add("darle un repaso al piso", "limpiar el piso")
add("poner una lavadora de ropa", "poner una lavadora")
add(
    "sacar al perrete|sacar al perrillo|sacar al peludete|bajar al perrete|bajar al perrillo|bajar al can|sacar al perrín|bajar al lomito|dar una vuelta con el perrete|darle un garbeo al perro|dar un garbeo con el perro|sacar al perro a dar un garbeo",
    "pasear al perro",
)
add("ponerle de comer al michi|echarle de comer al michi", "dar de comer al gato")
add("ponerle el pienso al michi", "ponerle el pienso al gato")
add("dejar listo el informe", "terminar el informe")
add("dar salida al correo", "enviar el correo")
add("dar respuesta al correo", "responder al correo")
add("atender los correos pendientes", "responder los correos pendientes")
add("despachar el correo", "gestionar el correo")
add("hacer llegar la documentación|remitir la documentación", "enviar la documentación")
add("proceder a la revisión del informe", "revisar el informe")
add("efectuar el pago", "realizar el pago")
add("efectuar la transferencia", "hacer la transferencia")
add("cursar la baja", "tramitar la baja")
add("pasar a limpio los apuntes", "poner en limpio los apuntes")
add("coger el bondi|tomar la guagua|agarrar el colectivo", "tomar el autobús")
add("ir a la ofi", "ir a la oficina")
add("llegarme al súper", "ir al supermercado")
add("tirar para el curro", "ir al trabajo")
add("hacer la súper", "hacer la compra")
add("enchufar los cascos", "cargar los auriculares")
add("poner el cargador al móvil y a los cascos", "cargar el móvil y los auriculares")
add("cargar el celu", "cargar el móvil")

for lead in (
    "darle un toque",
    "dar un toque",
    "pegar un toque",
    "pegarle un toque",
    "dar un telefonazo",
    "echar una llamada",
    "meter una llamada",
    "hacerle una llamada",
    "pegar un telefonazo",
    "pegarle un telefonazo",
):
    LOCAL[lead + " a"] = "llamar a"
    LOCAL[lead + " al"] = "llamar al"
for lead in (
    "pegarle una ojeada",
    "pegarle una mirada",
    "echar una ojeada",
    "echarle un ojo",
    "echarle un vistazo",
    "darle un vistazo",
    "echar un vistazo",
    "pegar una ojeada",
    "dar una ojeada",
    "echarle una ojeada",
):
    for tail, article in [
        ("al", "el"),
        ("a la", "la"),
        ("a los", "los"),
        ("a las", "las"),
    ]:
        LOCAL[lead + " " + tail] = "revisar " + article
for lead in (
    "darle caña",
    "meterle caña",
    "darle candela",
    "meterle candela",
    "darle estopa",
    "meterle mano",
    "darle duro",
    "darle un tiento",
):
    for tail, meaning in [
        ("al temario", "estudiar el temario"),
        ("a mates", "estudiar matemáticas"),
        ("a los apuntes", "repasar los apuntes"),
        ("al tfg", "trabajar en el TFG"),
        ("a los deberes", "hacer los deberes"),
        ("al examen", "estudiar para el examen"),
        ("al estudio", "estudiar"),
        ("al gym", "entrenar en el gimnasio"),
    ]:
        LOCAL.setdefault(lead + " " + tail, meaning)

# Additional complete actions in the reference dictations. Do not turn
# reactions, habits or negative commands into action aliases.
EXTRA = {
    "ir a por pan": "comprar pan",
    "ir a por el pan": "comprar pan",
    "hacer un mandaíllo": "hacer un recado",
    "mirar el trabajo que tenemos a medias": "revisar el trabajo pendiente",
    "pasar un momento por la panadería": "ir a la panadería",
    "ponerme con lo del informe": "avanzar con el informe",
}
def reindex_language():
    global BUILTIN, DEFINITIONS, KNOWN
    BUILTIN = PhraseIndex({**TAREAS, **LOCAL, **EXTRA})
    DEFINITIONS = {
        key(a): b
        for source in (GIROS, TAREAS, PHRASES, LOCAL, GLOSS)
        for a, b in source.items()
    }
    KNOWN = set(DEFINITIONS)


reindex_language()

INTENT = re.compile(
    r"\b(?:apuntame|apunta|anotame|anota|recuerdame|me toca|quiero|toca|necesito|tengo que|debo|hay que|he de|voy a|me gustaria|tendria que|tendre que|me vendria bien|me convendria|anote|anoteme|agendame|programame|me puedes apuntar)\b"
)
SOFT = re.compile(
    r"\b(?:no (?:me )?(?:lo |la )?des por (?:hecho|seguro|confirmado)|no (?:te )?lo (?:puedo )?confirmo|no esta (?:nada )?(?:confirmad[oa]|claro|decidido)|"
    r"sin compromiso|no (?:es|estoy) (?:nada )?segur[oa]|no (?:lo )?tengo (?:nada )?claro|no (?:me )?he decidido|no (?:lo )?se (?:aun|todavia)|aun no lo se|ya (?:si eso|vere|veremos)|"
    r"lo mismo|a lo mejor|igual al final|si acaso|por si acaso|solo (?:es|era) una (?:idea|posibilidad)|esta por ver|esta en el aire|me lo estoy pensando|si me da la vida|si (?:me )?sobra tiempo|segun se de)\b"
)
STOP_LAST = re.compile(
    r"\b(?:no (?:hace falta (?:que )?|quiero que )?(?:me )?(?:lo |la |eso )?(?:apuntes|anotes|agendes|guardes|pongas|metas|recuerdes)(?: (?:esto|eso|esta ultima|lo ultimo))?"
    r"(?: (?:como tarea|en la lista|en tareas|de momento|por ahora|todavia|por favor))?|(?:esto |eso )?no (?:es|cuenta como) (?:una |ninguna )?(?:tarea|faena)(?: ni (?:nada|na))?|"
    r"(?:eso |esto )?(?:dejalo|dejala|dejame eso) fuera|(?:eso |esto )?ni (?:me )?lo apuntes)\s*$"
)
BACKUP = re.compile(
    r"(?:,?\s+(?:pero )?)(?P<cond>si no (?:me da tiempo|me da la vida|puedo|escampa|llego|termino|acabo|hay tiempo)|si llueve)[, ]+(?:lo |la )?(?:dejo|dejamos|paso|pasamos|aplazo|aplazamos)(?: (?:pa|para))? (?P<alt>"
    + DATE
    + r"|(?:pal )?(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo))\s*[.!]?$"
)
TWO = re.compile(r"\ba las? (" + HH + r")\s+o\s+(?:a las? )?(" + HH + r")\b")
SENTENCE = re.compile(r"[^;.!?\n]+")
GROUP = ("tasks", "pending", "habits")
LEAD = re.compile(
    r"^(?:(?:oye|bro|hola|mira|a ver(?: hijo)?|una cosilla|bueno|pues|vale|en principio|porfa|por favor|si (?:eres|es|fuera|fuese|fueras) (?:tan )?amable)[, ]+)+"
)
NEGATED = re.compile(
    r"\b(?:no|tampoco|ya no|ni) (?:me |te |lo |la |quiero que |hace falta que )*(?:tengo que|tendre que|hay que|pienso|quiero|voy a|necesito|debo|toca|hace falta|me apetece|apuntes|anotes|agendes|guardes|pongas|metas|recuerdes)(?: (?:ni|que|ir a|volv(?:er|amos) a|lo de|eso de|hoy|manana|a las? \d\d?:\d\d))*[, ]*$"
)
TRAILING_DOUBT = re.compile(
    r"(?:,? (?:pero )?)(?:no (?:me )?(?:lo |la )?des por (?:hecho|seguro|confirmado)|aun no lo se|no lo se todavia|no es seguro|no lo tengo claro)[.! ]*$"
)


def idioms(text, personal):
    if re.search(r'[«»"“”]|(?:^|\s)(?:ejemplo|dijo|escribió|supongamos)\b', text, re.I):
        return []
    edits = list(personal)
    used = [(a, b) for a, b, _, _ in edits]
    for start, end, a, b in spans(text, BUILTIN):
        if not any(start < right and end > left for left, right in used) and key(
            a
        ) != key(b):
            edits.append((start, end, a, b))
    return sorted(edits)


# A qualification at the end of one request shouldn't swallow the activity.
QUALIFIER = re.compile(
    r"(?:,\s*|\s+)(?:pero )?(?:(?:tu )?(?:tampoco |no )(?:lo )?des por (?:hecho|seguro)(?: todavia)?|"
    r"(?:ni|no) esta confirmado(?: ni nada)?|solo se me ha pasa(?:d)?o por la cabeza|"
    r"todavia no lo tengo claro|no se si estara(?: ella)?|no lo tengo nada claro todavia)[.! ]*$"
)
HUNCH = re.compile(
    r"^(?:(?:oye|pues|mira|a ver(?: hijo)?(?: que te digo yo)?|bueno|bro)[, ]+)*"
    r"(?:solo )?(?:se me ha pasa(?:d)?o por la cabeza|habia pensao|habia pensado|tenia pensao|tenia pensado) "
    r"(?=(?:ir|[a-z]+(?:ar|er|ir)(?:me|lo|la|le)?)\b)"
)
DAWN = re.compile(r"\bantes de que cante el gallo(?: casi)?\b")


def rewrite_plan(text, previous, personal):
    cfg = runtime.get()
    aliases = cfg.get("aliases", {})
    replacements = idioms(text, personal)
    # A purpose inside a known activity (comida para llevar) is not a
    # second intent. Parse the head and restore the whole label by source span.
    changes = [
        (
            a,
            b,
            re.split(r"\s+para (?=[a-záéíóúñ]+(?:ar|er|ir)\b)", value, maxsplit=1)[0]
            if (phrase in TAREAS or phrase in EXTRA) or phrase in aliases
            else value,
        )
        for a, b, phrase, value in replacements
    ]
    n = fold_offsets(text)
    if not re.search(r'[«»"“”¿?]', text):
        for m in re.finditer(
            r"\b(?:hazme el favor de (?:apuntar|anotar)(?:me)?|tenga a bien anotar|le ruego (?:que )?(?:anote|registre)|agradeceria (?:que )?(?:anotara|anotase|registrara|me recordara)|seria tan amable de (?:apuntar|anotar)(?:me)?|hazme memoria (?:de|pa)|acuerdame|apuntame ahi|ponme un aviso (?:pa|para)|haz el favor de anotarme)\b",
            n,
        ):
            if not any(a < m.end() and b > m.start() for a, b, _, _ in replacements):
                changes.append((*m.span(), "recuérdame"))
        for m in re.finditer(r"\b(?:pa|pa['’]) (?=manana|hoy|pasado manana)", n):
            changes.append((*m.span(), "para "))
    qualified = hunch = dawn = None
    if len(n) < 320 and not re.search(r'[?¿«»"“”#\n;]', n):
        if not re.search(r"[.!]\s*\w|\b(?:ejemplo|dijo|escribio|supongamos)\b", n):
            hunch = HUNCH.match(n)
            if hunch and not any(a < hunch.end() for a, _, _, _ in personal):
                changes.append((*hunch.span(), "quiero "))
            dawn = DAWN.search(n)
            if dawn and not re.search(
                r"\b(?:no|pero|me levanto|me despierto|sobre las|a las?)\b", n
            ):
                changes.append((*dawn.span(), "por la mañana"))
            else:
                dawn = None
            cue = QUALIFIER.search(n)
            if (
                cue
                and (INTENT.search(n[: cue.start()]) or hunch)
                and not re.search(
                    r"\b(?:no|ni|tampoco|sin|nunca|excepto|salvo|dijo|ejemplo|pero|y)\b",
                    n[: cue.start()],
                )
            ):
                qualified = cue
                changes.append((*cue.span(), "."))
        lead = LEAD.match(n)
        if not hunch and lead and ("amable" in lead[0] or IF.match(n[lead.end() :])):
            changes.append((*lead.span(), "oye, "))
        # Extract one activity, then reattach alternatives from original evidence.
        if len(list(INTENT.finditer(n))) == 1 and not re.search(
            r"\b(?:ni|salvo|excepto|ejemplo|nunca|dijo)\b", n
        ):
            suffix = TRAILING_DOUBT.search(n)
            core = n[: suffix.start()] if suffix else n
            pair = TWO.search(core)
            if (
                pair
                and pair[1] != pair[2]
                and not core[pair.end() :].strip(" .!")
                and len(re.findall(r"\b" + HH + r"\b", core)) == 2
                and not re.search(
                    r"\b(?:y|o|no|hasta|desde|entre)\b", core[: pair.start()]
                )
            ):
                changes.append((pair.end(1), len(n), "."))
            elif (
                not qualified
                and suffix
                and not pair
                and not re.search(r"\b(?:no|y|o|si|pero)\b", core)
            ):
                changes.append((*suffix.span(), "."))
    changed, bounds = rewrite(text, changes)
    token = runtime.set({**cfg, "aliases": {}})
    try:
        p = previous(changed)
    finally:
        runtime.reset(token)
    if changes:
        remap(p, bounds, text, 0)
    if p.get("veto41") or re.search(r'[«»"“”]', text):
        return p
    if replacements:
        for r in active(p):
            i, j = r["source"]
            for a, b, phrase, value in replacements:
                if a <= i < j <= b and (
                    phrase in aliases or (phrase in TAREAS or phrase in EXTRA)
                ):
                    # Some model spans omit the final word of a fixed expression.
                    if (i, j) != (a, b):
                        if not ACTION.match(norm(value)) or any(
                            q is not r and q["source"][0] < b and q["source"][1] > a
                            for q in active(p)
                        ):
                            continue
                        r["source"] = [a, b]
                        r["text"] = text[a:b]
                    r["title"] = value
                    r.pop("interpretation", None)
                    break
    scope(text, n, p)
    if not p.get("veto41") and replacements and len(text) <= 180:
        standalone(text, n, p, replacements, aliases)
    if len(active(p)) == 1:
        row = active(p)[0]
        if (qualified or hunch) and row in p["tasks"]:
            move(
                p, row, "pending", "conditional" if row.get("condition") else "possible"
            )
        if dawn and not row["fields"].get("time"):
            assign(row, text, "period", ["muy temprano"], *dawn.span())
    return p


def standalone(text, n, p, replacements, aliases):
    """Allow a taught standalone activity with only one date and time."""
    if len(replacements) != 1 or p["preferences"] or active(p) or p["excluded"]:
        return
    left, right, word, meaning = replacements[0]
    if (
        word not in aliases and word not in TAREAS and word not in EXTRA
    ) or not ACTION.match(norm(meaning)):
        return
    remaining = n[:left] + " " * (right - left) + n[right:]
    condition = language_pack.rules["condición"].match(remaining)
    if (
        condition
        and condition.end() <= left
        and not condition[0].startswith("si no hace falta")
    ):
        remaining = " " * condition.end() + remaining[condition.end() :]
    else:
        condition = None
    clock = list(re.finditer(r"\ba las? (" + HH + r")\b", remaining))
    dates = list(re.finditer(r"\b" + DATE + r"\b", remaining))
    if len(clock) > 1 or len(dates) > 1:
        return
    rest = re.sub(r"\ba las? " + HH + r"\b|\b" + DATE + r"\b", " ", remaining)
    rest = re.sub(r"[, .!]+", " ", rest).strip()
    if rest not in (
        "",
        "me toca",
        "toca",
        "quiero",
        "apunta",
        "apuntame",
        "tengo que",
        "recuerdame",
        "debo",
        "necesito",
    ):
        return
    if p["modifications"]:
        # An adjective like "pendiente" within the known activity can be
        # misclassified as a command to change an existing draft.
        if len(p["modifications"]) != 1 or not rest or word not in TAREAS:
            return
        i, j = p["modifications"][0]["source"]
        if not (left <= i < j <= right):
            return
    if not re.fullmatch(
        r"[ .!,]*|(?:[ .,]*(?:" + DATE + r"|a las? " + HH + r"))+[ .!]*", n[right:]
    ):
        return
    r = {
        "title": meaning,
        "text": text[left:right],
        "source": [left, right],
        "fields": {},
        "state": "firm",
        "evidence": [],
    }
    if dates:
        d = dates[0]
        assign(r, text, "date", [text[slice(*d.span())]], *d.span())
    if clock:
        c = clock[0]
        assign(r, text, "time", [c[1].zfill(5)], *c.span())
    p["modifications"] = []
    if condition:
        i, j = condition.span()
        r.update(condition=text[i:j], condition_source=[i, j], state="conditional")
        r["evidence"].append(evidence(text, i, j, "condition"))
        p["pending"].append(r)
    else:
        p["tasks"].append(r)


def repeat_times(text, plan):
    # Split coordinated occurrences of ONE definite action, never a choice or interval.
    if len(text) > 300 or len(active(plan)) != 1 or len(plan["tasks"]) != 1:
        return plan
    row = plan["tasks"][0]
    n = fold_offsets(text)
    if (
        row.get("state") != "firm"
        or row.get("condition")
        or row.get("alternatives")
        or row.get("suggested_time")
        or row.get("schedule_unresolved")
        or any(
            k in row["fields"]
            for k in ("duration", "end_time", "time_window", "period")
        )
        or re.search(
            r"\b(?:entre|desde|hasta|o|si|no|igual|sobre|antes|despues|perdon|mejor|ejemplo|dosis)\b|medic|pastill|inyecc|insulin|[?¿]",
            n,
        )
    ):
        return plan
    times = list(re.finditer(r"\b" + HH + r"\b", n))
    if not (2 <= len(times) <= 6 and times[0].start() >= row["source"][1]):
        return plan
    values = [t[0].zfill(5) for t in times]
    if len(set(values)) != len(values) or not re.search(
        r"\ba las? $", n[: times[0].start()]
    ):
        return plan
    for i, (a, b) in enumerate(zip(times, times[1:])):
        gap = n[a.end() : b.start()]
        if not re.fullmatch(
            r"\s*(?:,|,?\s+y)\s+(?:(?:tambien|de nuevo|otra vez) )?(?:a las? )?", gap
        ):
            return plan
        if i == len(times) - 2 and "y" not in gap:
            return plan
    plan["tasks"] = []
    for stamp, t in zip(values, times):
        copy = deepcopy(row)
        assign(copy, text, "time", [stamp], *t.span())
        plan["tasks"].append(copy)
    return plan


def active(p):
    return [
        r
        for g in GROUP
        for r in p.get(g, [])
        if r.get("source") and r.get("state") != "reference"
    ]


def omit(p, r):
    for group in GROUP:
        if r in p[group]:
            p[group].remove(r)
    p.setdefault("excluded", []).append(r)
    if not active(p):
        p["veto41"] = True


def scope(text, n, p):
    for sentence in SENTENCE.finditer(n):
        rows = sorted(
            (
                r
                for r in active(p)
                if sentence.start() <= r["source"][0] < sentence.end()
            ),
            key=lambda r: r["source"][0],
        )
        for row in rows:
            left, end = row["source"]
            before = n[max(sentence.start(), left - 130) : left]
            if NEGATED.search(before) or any(
                not before[m.end() :].strip(" ,") for m in language_pack.rules["excluir lo siguiente"].finditer(before)
            ):
                omit(p, row)
            elif re.search(r" a las?$", n[left:end]) and re.match(
                r"\s+" + HH + r"\b", n[end:]
            ):
                cut = left + n[left:end].rfind(" a la")
                row["source"] = [left, cut]
                row["text"] = text[left:cut]
                row["title"] = re.sub(r" a las?$", "", row["title"])
        rows = [row for row in rows if row not in p["excluded"]]
        if not rows:
            continue
        last = rows[-1]
        a, b = last["source"]
        veto = STOP_LAST.search(sentence[0].rstrip(" ,"))
        if not veto:
            veto = next(
                (
                    m
                    for m in language_pack.rules["exclusión"].finditer(sentence[0])
                    if not sentence[0][m.end() :].strip(" ,")
                ),
                None,
            )
        if veto:
            left = sentence.start() + veto.start()
            between = n[b:left]
            if (
                left >= b
                and not re.search(
                    r"\b(?:lo de|eso de|en cuanto a|un descanso|tomar(?:me)? un respiro)\b",
                    between,
                )
                and not any(
                    b <= x.get("source", [-1])[0] <= left for x in p.get("excluded", [])
                )
            ):
                omit(p, last)
                rows.pop()
        for index, r in enumerate(rows):
            a, b = r["source"]
            left = rows[index - 1]["source"][1] if index else sentence.start()
            right = (
                rows[index + 1]["source"][0]
                if index + 1 < len(rows)
                else sentence.end()
            )
            front = n[left:a].rsplit(",", 1)[-1]
            tail = n[b:right]
            if index + 1 < len(rows):
                tail = re.split(
                    r"\b(?:y|tambien|luego|despues|pero)\b|,", tail, maxsplit=1
                )[0]
            soft = (
                SOFT.search(tail)
                or SOFT.search(front)
                or language_pack.rules["duda"].search(front)
                or language_pack.rules["duda"].search(tail)
            )
            # Preserve the actual condition and its original offsets. Do not copy
            # conditions from the following task or from a neighbouring sentence.
            if len(rows) == 1 and not r.get("condition") and r in p["tasks"]:
                cue = language_pack.rules["condición"].search(n, b, right) or language_pack.rules["condición"].search(n, left, a)
                if cue and not re.search(
                    r"\b(?:ni|no|dudo|ejemplo)\b",
                    n[max(left, cue.start() - 12) : cue.start()],
                ):
                    i, j = cue.span()
                    if (
                        not n[j : right if i >= b else a].strip(" ,")
                        or n[j : j + 1] == ","
                    ):
                        r["condition"] = text[i:j]
                        r["condition_source"] = [i, j]
                        r.setdefault("evidence", []).append(
                            evidence(text, i, j, "condition")
                        )
                        soft = True
            if soft and r in p["tasks"]:
                move(
                    p, r, "pending", "conditional" if r.get("condition") else "possible"
                )
            if norm(str(r.get("condition", ""))).strip() in {"si eso", "si acaso"}:
                r.pop("condition", None)
                r.pop("condition_source", None)
                remove_field(r, "condition")
                move(p, r, "pending", "possible")
            pair = TWO.search(n, b, right)
            if (
                pair
                and len(rows) == 1
                and pair[1] != pair[2]
                and not r["fields"].get("end_time")
                and not r.get("alternatives")
            ):
                values = [pair[1].zfill(5), pair[2].zfill(5)]
                remove_field(r, "time")
                r.update(
                    short_clock=True,
                    schedule_unresolved=True,
                    clock_choices=values,
                    tentative_schedule={"time": values},
                )
                move(
                    p, r, "pending", "conditional" if r.get("condition") else "possible"
                )
    for group in GROUP:
        p[group].sort(key=lambda r: r.get("source") or [len(text)])
    alt = BACKUP.search(n)
    rows = active(p)
    if alt and len(rows) == 1 and rows[0]["source"][1] <= alt.start():
        row = rows[0]
        if not row.get("condition") or norm(str(row["condition"])).startswith(
            alt["cond"]
        ):
            i, j = alt.span("alt")
            if n[i:j].startswith("pal "):
                i += 4
            row["tentative_date"] = evidence(text, i, j, "tentative_date")
            row.pop("condition", None)
            row.pop("condition_source", None)
            remove_field(row, "condition")
            row["tentative_date"]["fallback_if"] = text[slice(*alt.span("cond"))]
            row["evidence"].append(evidence(text, *alt.span("cond"), "fallback_if"))
            dates = [
                m
                for m in re.finditer(r"\b" + DATE + r"\b", n[: alt.start()])
                if not n[: m.start()].endswith(("la ", "las "))
            ]
            if len(dates) == 1:
                d = dates[0]
                assign(row, text, "date", [text[slice(*d.span())]], *d.span())
            move(p, row, "pending", "possible")


GENERIC = re.compile(
    r"(?:hacer(?:me)?|echar(?:me)?|dar(?:me|le)?|poner(?:me)?(?: con)?|pasar|preparar|sacar|ir a) (?:el |la |los |las |un |una |mi |mis |al |a la )?(\w+)"
)
PERSONAL = re.compile(
    r"(?:(?:ponerme en |activar |hacer |entrar en )?(?:el )?modo [\w-]+(?: [\w-]+)?|(?:hacer|preparar|ir a|ponerme con) (?:lo (?:de (?:siempre|antes)|mio|nuestro)|la (?:ronda|pirula|movida)|el (?:tinglado|chirimbolo|chanchullo))|(?:hacer|ir a) (?:la|el) de siempre)"
)
OBJECT = re.compile(
    r"(?:regar|limpiar|lavar|ordenar|reparar|cargar|recoger|guardar|arreglar|revisar|buscar) (?:el|la|los|las|mi|mis) ([\w-]{4,24})"
)
COMMON = set(
    "repasar revisar programar descargar currar entrenar trotar pasear entregar comprar imprimir preparar cocinar ducharme acostarme presentarme llevarle ayudarle devolverle llamarle merendar desayunar ponerme apuntarme renovar ordenar fichar tender estudiar limpiar regar reclamar cambiar asistir coordinar comunicar tramitar configurar actualizar probar comprobar practicar visitar estirar esquilar trenzar contestar lavar recoger ir volver planificar organizar trabajar limpiar arreglar enviar sacar llamar reponer reservar grabar gestionar telefonear firmar hacer abrir cerrar pasearme poner".split()
)
STOP_QUESTION = re.compile(
    r"\b(?:no (?:me |te |lo |la |quiero |hace falta )*(?:apuntes|pongas|anotes|registres|guardes|recuerdes|quiero)|no tengo que|nunca|ni se te ocurra|tampoco|sin apuntar|ejemplo|dijo|escribio|ya (?:esta hecho|lo hice|la hice)|en vez de|no hace falta|olvida|descarta|borra|datos personales)\b"
)
TIME_TAIL = re.compile(
    r"\s+(?:a las?\b|a mediodia|sobre las?\b|el (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)|por la\b|esta (?:tarde|noche)|hoy|manana|pasado manana|todos los\b|cada\b|si\b|cuando\b|durante\b|por favor\b)"
)
MISSING_REQUEST = re.compile(
    r"(?:^|[, ]+)(?:tengo que|me toca|quiero|toca|recuerdame|apuntame|apunta|debo|anotame|necesito)\s+([^.;!?]+)[. !]*$"
)


def unknown(candidate):
    a = canonical(candidate).strip(" .!,")
    n = norm(a)
    if not safe(a) or key(a) in KNOWN or len(a.split()) > 7:
        return
    if re.fullmatch(r"lo (?:de (?:siempre|antes)|mio|nuestro|del? [\w-]{4,24})", n):
        return a
    if re.fullmatch(
        r"(?:dar(?:le|les)?|echar(?:le|les)?|meter(?:le|les)?) (?:cana|candela|vidilla|estopa|mano|duro|un tiento|un meneo|un agua) (?:al? |a los |a la |a las )[\w-]+(?: [\w-]+){0,2}",
        n,
    ):
        return a
    if PERSONAL.fullmatch(n):
        pos = n.find("modo ")
        return a[pos:] if pos >= 0 else a
    if re.fullmatch(r"(?:el|la|los|las) ([\w-]{4,24})", n) and not known(a.split()[-1]):
        return a
    matched = GENERIC.fullmatch(n)
    if matched and len(matched[1]) >= 4 and not known(a.split()[-1]):
        return a
    if (
        OBJECT.fullmatch(n)
        and not known(a.split()[-1])
        and candidate.strip().split()[-1].islower()
    ):
        return a.split()[-1]
    head = n.split(" ")[0]
    if len(head) >= 5 and ACTION.fullmatch(head) and head not in COMMON:
        base = re.sub(r"(ar|er|ir)(?:me|se|les?|las?|los?)$", r"\1", a.split()[0])
        if not (known(base) or norm(base) in COMMON):
            return a
    if " " not in a and len(a) >= 4 and not known(a) and not ACTION.fullmatch(n):
        return a


def find_gaps(t, p, personal):
    if (
        len(t) > 4000
        or p.get("veto41")
        or p.get("modifications")
        or re.search(r'[?¿«»"“”#]', t)
    ):
        return []
    n = fold_offsets(t)
    if not (
        INTENT.search(n)
        or "modo " in n
        or (len(n) <= 180 and re.search(r"\ba las? " + HH + r"\b", n))
    ):
        return []
    gaps = []
    for group in GROUP:
        for r in list(p[group]):
            if (
                not r.get("source")
                or r.get("alternatives")
                or r.get("interpretation")
                or r.get("linked_sources")
            ):
                continue
            left, right = r["source"]
            context = n[max(n.rfind(ch, 0, left) for ch in ".;\n!?") + 1 : left]
            if STOP_QUESTION.search(context) or (
                len(n) > 220 and not INTENT.search(context)
            ):
                continue
            if any(start < right and end > left for start, end, *_ in personal):
                continue
            if group == "habits":
                head = re.match(
                    r"(?:(?:me )?toca|tengo que|quiero|debo) ", n[left:right]
                )
                if not head and not INTENT.search(context):
                    continue
                if head:
                    left += head.end()
            alias = unknown(t[left:right])
            if not alias or len(gaps) >= 5:
                continue
            saved = deepcopy(r)
            p[group].remove(r)
            dest = group
            if group == "habits":
                dest = "pending"
                saved.update(
                    text=t[left:right],
                    title=t[left:right],
                    source=[left, right],
                    state="possible",
                )
            gaps.append(dict(alias=alias, original=t, row=saved, group=dest))
    if (
        not gaps
        and not STOP_QUESTION.search(n)
        and not active(p)
        and not p.get("excluded")
        and not p.get("preferences")
        and len(t) < 190
        and not personal
    ):
        m = MISSING_REQUEST.search(n) or re.search(r"\b(modo [\w-]+)\b", n)
        if m and not re.search(r"\b(?:no|pero|tampoco|ni|sin|mejor|ejemplo|o)\b", n):
            fragment = n[slice(*m.span(1))]
            end = TIME_TAIL.search(fragment)
            candidate = t[
                m.start(1) : m.start(1) + (end.start() if end else len(fragment))
            ]
            full = re.split(
                r"\s+(?:a las? (?=\d)|hoy\b|mañana\b|por la (?:mañana|tarde|noche)\b)",
                t[slice(*m.span(1))],
                maxsplit=1,
                flags=re.I,
            )[0]
            alias = unknown(full) or unknown(candidate)
            if alias:
                gaps.append(dict(alias=alias, original=t))
    return sorted(gaps, key=lambda x: x.get("row", {}).get("source", [0]))


def original_plan(gap, meaning):
    """Recover only the affected rows, not duplicates of unrelated proposals."""
    plan = {name: [] for name in GROUPS}
    for item in [gap, *gap.get("same_utterance", [])]:
        row = deepcopy(item["row"])
        if meaning:
            alias = gap["alias"]
            if ACTION.match(norm(meaning)):
                row["title"] = meaning
            else:
                orig = gap["original"][slice(*row["source"])]
                if key(orig) == key(alias):
                    continue
                row["title"] = rewrite(
                    orig,
                    [
                        (a, b, value)
                        for a, b, _, value in expand(orig, {alias: meaning})
                    ],
                )[0]
        plan[item["group"]].append(row)
    return plan
