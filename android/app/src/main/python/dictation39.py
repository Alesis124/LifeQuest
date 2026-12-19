"""Conservative, offset-preserving repairs for individual clauses in Spanish dictation.

Always start with the regular model. Resolve only bounded clauses with a clear
action and time or prerequisite. Uncertain lists, references, ranges and edits
stay with the previous discourse parser. No task catalogue or persistence here.
"""

import itertools
import re
from copy import deepcopy

from assistant17 import minutes
from discourse_dev import add_e, infinitive, record
from guards20 import REPORT
from scope37 import HOURS, clocks
from scoped import fold_offsets
from short38 import BLOCK, HEAD, SAFE_MULTI, options

GROUPS = ("tasks", "pending", "habits")
DAY = r"(?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)"
CALENDAR = re.compile(
    r"\b(?:(?P<repeat>(?:todos los |los |cada )"
    + DAY
    + r"|diariamente|todos los dias|cada dia|a diario)|(?P<date>pasado manana|hoy|manana|(?:el )?(?:proximo )?"
    + DAY
    + r"))\b"
)
DURATION = re.compile(
    r"\b(?P<lead>durante|por|unos?|dedicar)\s+(?P<value>un cuarto de hora|tres cuartos de hora|media hora|(?:una|dos) horas? y media|(?:un par de|\d{1,3}|un|una|dos|tres|cuatro|cinco|diez|quince|veinte|treinta|cuarenta|sesenta) (?:horas?|minutos?))\b"
)
# Commands to change, complete or delete existing data are never additions.
INTENT = re.compile(
    r"\b(?:"
    r"(?:(?:le|te|les|os) (?:pido|ruego|agradeceria|solicito)|quisiera|me (?:vendria bien|gustaria)|necesito|quiero|agradeceria) que (?:me )?(?:apunt|anot|agend|registr|program|recuerd)(?:e|es|en|aras|ara|aran|ases)(?: lo de)?"
    r"|(?:serias?|sea|seas) tan amable de (?:apuntarme|anotarme|recordarme|anotar|apuntar|recordar)"
    r"|(?:me )?(?:tienes|tiene|debes|deberias) (?:que )?(?:apuntar|anotar|recordar|programar|agendar)(?:me)?"
    r"|(?:deberia|debo|tengo que) (?:acordarme|recordarme) de"
    r"|(?:(?:te pido|le ruego|quisiera|me gustaria|quiero|necesito) que (?:me )?)?(?:hacer el favor de |hazme el favor de |acuerdate de |no te olvides de )?(?:apuntarme|anotarme|recordarme|anotar|apuntar|recordar|dejame apuntado|dejame anotado|pon en (?:mi |la )?(?:lista|agenda)|agendar|agendame|reservame un hueco para|meteme|apuntalo|anotalo)(?: (?:lo de|que))?"
    r"|(?:te pido que |(?:quiero|necesito) que (?:me )?)?(?:apunt(?:a|ame|e|eme|es)|anot(?:a|ame|e|eme|es)|agregame|ponme|programame|recuerdame|recuerde|recordame|acuerdame|agendame|(?<!la )(?<!mi )agenda|anademe|anade|avisame)(?: (?:un )?(?:aviso|recordatorio))?(?: (?:de|para|que))?"
    r"|(?:dejame|deja) (?:anotado|apuntado)|(?:tengo|tendre|tendria|tenemos|tngo|tgo|hay|voy a tener) (?:que|q|ke)|(?:me |nos )?(?:toca|corresponde|hace falta)"
    r"|me encargo de|debo|debere|quiero|quisiera|necesito|he de|voy a|preciso|tengo previsto|pienso|me gustaria|deberia acordarme de"
    r")\b"
)
# Conversational transitions only. Never split the minutes in "y media".
JOIN = re.compile(
    r"(?:[.;!\n]+|(?<!\w)(?:y\s+)?(?:luego|despues(?! de)|a continuacion|seguidamente|por ultimo|mas tarde)\b(?!\s+(?:se|no|me olvido|procrastino))|\by\s+(?=(?:a las?\b|(?:no )?(?:me |lo |la )?(?:apunt|anot|pong)|(?:tambien )?"
    + INTENT.pattern
    + r"))|\bpero\s+(?=no\b))"
)
FIX = re.compile(
    r"\b(?:(?:no|bueno|espera|un momento)[ ,]+){0,3}(?:mas bien|mejor|rectifico|corrijo|digo|perdon(?:a)?|quise decir|queria decir|en realidad)(?:[ ,]+(?:queria decir|quise decir|digo))?(?=[\s,.!]*(?:a las? |las? )?(?:\d{1,2}:|\d{1,2}\b|una |dos |tres |cuatro |cinco |seis |siete |ocho |nueve |diez |once |doce ))"
)
OPEN = re.compile(
    r"\b(?:antes de que (?:se me (?:pase|olvide)|me olvide)|hazme (?:el |un )?favor|lo (?:primero|segundo|ultimo) (?:seria|es)|a lo que iba|para empezar|por fin|bueno pues|ahora si|si haces el favor|como favor|(?:un )?(?:momento|segundo|momentito)|permi(?:ta|te)me (?:concretar|aclarar|explicarme|precisar)|pues nada|una cos(?:a|illa)(?: rapida| mas)?|para (?:organizar|planificar) (?:el dia|la jornada|la semana|mi agenda|mis tareas)|(?:te |le )?agradeceria (?:lo siguiente|que)|si (?:no (?:es|te es) molestia|es tan amable|haces el favor|te parece bien)|a ver si me organizo|a ver|vamos a ver|por favor|por cierto|porfa|porfi|plis|please|xfa|pls|mira|oye|escucha|ey+|hey|hola+|buenas+|buenos dias|buenas tardes|tio|bro|vale|ok|pues|bueno|venga|anda|ea|dale|hola|eh+|en plan|digamos|tambien|y|entonces|ahora bien|lo primero|lo siguiente|por ultimo|primero|despues|ademas)\b[ ,:¡!¿?]*"
)
END = re.compile(
    r"(?:^|[ ,])(?:por (?:favor|fi)|porfa(?:vor)?|porfi|plis|pls|grx|xfa|porfis|(?:mil |muchas )?gracias(?: de antemano)?|anda|dale|vale|y (?:ya (?:esta|estaria)|listo|punto|nada mas|santas pascuas|con eso (?:basta|voy servido))|te (?:lo )?agradezco|(?:le |te |les )?quedo (?:muy )?agradecid[oa]|si (?:puedes|te parece|haces el favor|no te (?:importa|molesta)))\s*$"
)
# "Si no llueve" is a prerequisite. A negative in the action is a veto.
IF = re.compile(
    r"\b(?:(?:pero )?(?:solo |unicamente |solamente )?)?(?P<cond>si|siempre que|siempre y cuando|en cuanto|a condicion de que|en caso de que|cuando)\s+(?=\w)"
)
DOUBT = re.compile(
    r"\b(?:algo asi|posiblemente|por si|quizas|en duda|si acaso|puede ser|faltaria|antes|esta tarde|por la|esta noche|solamente si|en un rato|en media hora|apenas|ni|nunca|jamas|tampoco|sin|si|no|apenas|nada|nadie|segun|salvo|excepto|o|u|tal vez|quiza[s]?|puede que|igual|a lo mejor|a ver si|me han|me ha|ayer|anoche|hice|solia|me dijeron|dijeron|creo|dudo|estoy pensando|pensaba|estaria|haria|puede|podria|deberia(?! (?:acordarme|recordarme) de)|aun|todavia|falta confirmar|por decidir|en teoria|en principio|estaba|iba|tenia|suele|(?<!el )(?<!al )(?<!un )(?<!del )suelo|normalmente|he hecho|ya (?:lo|la|esta|he|las|los)|antes de|despues de|a partir de|hasta|menos de|entre|hacia|alrededor|aproximadamente|casi|sobre|tipo|de momento|quizas|supongo|quizas|probablemente|depende|dice|dijo|quiere|tiene que|le toca|has de|habria|querria|olvida|descarta|deja fuera|borra|cambia|edita|reprograma|mueve|elimina|cancel[ao]|anula|quita|mejor|confirma|terminad[oa]|hech[oa]|ejemplo|levantarme|despertarme|madrugar|pastillas?|comprimidos?|medicacion|medicamentos?|dosis|inyeccion|insulina|antibiotico|mg|jarabe|(?:[ap]\s*m))\b"
)
NEGATIVE = re.compile(
    r"\b(?:no (?:(?:me|lo|la|te|las|los|le) ){0,3}(?:apuntes|anotes|pongas|metas|incluyas|agregues|anadas|recuerdes|programes|agendes|registres|guardes|apuntar|anadir|poner|anotar)|no (?:quiero|necesito) que (?:me )?(?:recuerdes|apuntes|anotes|pongas|agregues|anadas)|no hace falta (?:que (?:me |lo |la )*)?(?:apuntar\w*|anotar\w*|apuntes|anotes|anad\w*|recordar\w*|recuerdes|program\w*)|ni (?:se te ocurra|pensar en) (?:apuntar\w*|anotar\w*|agendar\w*|poner\w*|recordar\w*)|deja fuera|excluye|no (?:es (?:una )?(?:tarea|obligacion) mia|me corresponde|es para mi|es cosa mia|es mi tarea)|le toca a (?:otra persona|[a-z]+)|(?:esta|eso) ya esta hech[oa])\b"
)
META = re.compile(
    r"\b(?:ejemplos?|es (?:una )?cita textual|citando|frase de prueba|que (?:significa|quiere decir)|(?:me )?(?:han dicho|dijeron|dijo|ha dicho|escribio|ha escrito)|supongamos|imagina que|estoy probando|como (?:analizarias|interpretarias))\b"
)
QUOTE = re.compile(r'«[^»]+»|“[^”]+”|"[^"]+"|‘[^’]+’')
TRIM = " ,.;:!¡\n\t–-"
FILLER = re.compile(
    r"\b(?:que|q) (?:[a-z]+ ){0,3}(?:ando|voy|vamos|tengo|llevo|estoy|traigo|luego|se me|me conozco|ya voy|hoy voy|hoy vamos)\b"
)
LABEL = re.compile(r"[a-z][a-z'-]*(?:\s+[\w][\w'-]*){0,10}")


def blank(s, a, b):
    return s[:a] + " " * (b - a) + s[b:]


def bounds(s):
    return len(s) - len(s.lstrip(TRIM)), len(s.rstrip(TRIM))


def corrected(n):
    # Keep offsets even when reducing a multiword hesitation to a repair cue.
    for m in list(FIX.finditer(n)):
        if not clocks(n[: m.start()]):
            continue
        if len(m[0]) >= 5:
            n = n[: m.start()] + "mejor".ljust(len(m[0])) + n[m.end() :]
    return n


def omit_filler(s):
    """Blank courtesy, speech repairs and parenthetical asides without moving words."""
    # Strip a greeting only when punctuation delimits it. A question
    # such as "qué pasa si..." must stay in the dialogue, not the planner.
    s = re.sub(
        r"^\s*(?:(?:hola|buenas)[, ]+)?¿?(?:como (?:va|estas|andas)|que (?:tal|pasa))(?=[?,.!])[,?! ]*",
        lambda m: " " * len(m[0]),
        s,
    )
    # Adverbs specifying the precision or regularity of an explicit clock
    # are not the last word of the activity.
    s = re.sub(
        r"\b(?:concretamente|exactamente|en concreto|en punto|precisamente|especificamente|justo)(?=\s+a las?\b)",
        lambda m: " " * len(m[0]),
        s,
    )
    if any(m["repeat"] for m in CALENDAR.finditer(s)):
        s = re.sub(r"\bsiempre(?=\s+a las?\b)", lambda m: " " * len(m[0]), s)
    s = re.sub(
        r"(?:,\s*)(?:que no (?:se me (?:olvide|escape|pase)|doy abasto)|que (?:sigo|ando) sin (?:aclararme|tiempo)|a efectos de (?:orden|control|agenda)|y (?:me quedo tranquil[oa]|cerramos (?:el tema|esto)|eso es todo|ya me apaño))(?=\s*(?:,|$))",
        lambda m: " " * len(m[0]),
        s,
    )
    for _ in range(5):
        a, b = bounds(s)
        if a >= b:
            return s
        m = OPEN.match(s, a, b)
        if not m:
            break
        s = blank(s, a, m.end())
    a, b = bounds(s)
    m = END.search(s, 0, b)
    if m:
        s = blank(s, m.start(), b)
    for m in re.finditer(r",\s*([^,]{2,56})(?=,|$)", s):
        v = m[1].strip()
        if (
            FILLER.match(v)
            or v
            in (
                "por favor",
                "si es posible",
                "antes de que se me olvide",
                "para evitar demoras",
                "por razones de agenda",
                "por tema de plazos",
            )
        ) and not (
            clocks(v)
            or INTENT.search(v)
            or re.search(r"\b(?:si|pero|no quiero|no me|ni|tarea|salvo|cuando)\b", v)
        ):
            s = blank(s, m.start(), m.end())
    # Conversational openings that otherwise resemble an action or a condition.
    s = re.sub(
        r"^\s*(?:(?:hola|buenas)[, ]+)?¿?que tal\?[, ]*", lambda m: " " * len(m[0]), s
    )
    # Indirect polite reminders, including 'que no se te olvide apuntarme'.
    s = re.sub(
        r"^\s*(?:(?:que )?no se te olvide|(?:me )?(?:puedes|podrias)|a ver si (?:me )?puedes)\s+(?=(?:apuntar|recordar|poner|anotar|agendar|apuntarme|recordarme|anotarme|agendarme)\b)",
        lambda m: " " * len(m[0]),
        s,
    )
    s = re.sub(r"^\s*va\s+(?=" + INTENT.pattern + r")", lambda m: " " * len(m[0]), s)
    # A short aside separated from the request by a comma.
    for m in re.finditer(r"\b(?:q|que) (?:luego )?se me [^,]{1,39}(?=,|$)", s):
        if not (
            INTENT.search(m[0])
            or clocks(m[0])
            or re.search(r"\b(?:si|pero|no|cuando|salvo|antes)\b", m[0])
        ):
            s = blank(s, m.start(), m.end())
    return s


def scope(n):
    # A full stop between a clock and its explicit replacement belongs to
    # the same clause. An adjacent activity cannot inherit a discarded time.
    masked = corrected(n)
    spans = [(c.start, c.end) for c in clocks(masked) if c.revised]
    a = 0
    # 'Y' only joins two clauses here when both name a time and
    # the second starts with a verb, never in 'y cuarto' or a noun list.
    cuts = list(JOIN.finditer(masked))
    for m in re.finditer(
        r"\by\s+(?:tambien\s+)?(?=[a-z]+(?:ar|er|ir)(?:me|la|lo|se)?\b)", masked
    ):
        part = re.split(r"[.;!\n]", masked[m.end() :], maxsplit=1)[0]
        if clocks(part) and clocks(re.split(r"[.;!\n]", masked[: m.start()])[-1]):
            cuts.append(m)
    for m in sorted(cuts, key=lambda x: x.start()):
        if m.start() < a:
            continue
        if any(lo <= m.start() < hi for lo, hi in spans):
            continue
        if m[0].strip() == "luego" and re.search(r"\b(?:q|que) $", n[: m.start()]):
            continue
        if a < m.start():
            yield a, m.start()
        a = m.end()
    if a < len(n):
        yield a, len(n)


def extract_condition(s):
    matches = list(IF.finditer(s))
    if not matches:
        return s, None
    if len(matches) != 1:
        return None, None
    m = matches[0]
    left = m.start("cond")
    tail = s[m.end() :]
    br = re.search(
        r",|\bentonces\b|(?<!se )\b(?=(?:tengo q(?:ue)?|tngo q|tendre que|tengo que|me toca|quiero|debo|necesito|he de|recu[e]rdame|anota(?:me)?|apunta(?:me)?|ponme|quisiera|voy a)\b)",
        tail,
    )
    prefix = s[: m.start()].strip(TRIM)
    if br and (
        not prefix
        or not INTENT.search(prefix)
        and not clocks(prefix)
        and not infinitive(prefix)
    ):
        right = m.end() + br.start()
        if not s[right:].strip(TRIM):
            return None, None
    else:
        right = len(s.rstrip(TRIM))
    right = left + len(s[left:right].rstrip(TRIM))
    clause = s[left:right]
    if (
        len(clause) > 95
        or right <= m.end()
        or clocks(clause)
        or re.search(
            r"\b(?:si acaso|luego|(?<!se )apunta|dime|no se|no tengo claro|quiero|o|aunque|pero|tal vez)\b",
            clause,
        )
    ):
        return None, None
    return blank(s, m.start(), right), (left, right)


def simple_action(s, has_clock):
    """Locate a contiguous infinitive phrase or narrowly scoped appointment."""
    # Preambles can include a vocative. Require the remaining text to stand alone.
    a, b = bounds(s)
    if a >= b:
        return None
    explicit = False
    for _ in range(5):
        a, b = bounds(s)
        if a >= b:
            return None
        m = (
            OPEN.match(s, a, b)
            or INTENT.match(s, a, b)
            or re.compile(
                r"(?:lo de|concretamente|para|exactamente|siempre|tengo)\b"
            ).match(s, a, b)
        )
        if m:
            if (
                explicit
                and infinitive(s[a:b])
                and m[0] in ("agendar", "recordar", "apuntar", "anotar")
            ):
                break
            explicit |= m.re is INTENT
            s = blank(s, a, m.end())
            continue
        if infinitive(s[a:b]) and not re.match(r"(?:a ver|veras|favor)\b", s[a:b]):
            break
        intro = re.match(r"[^,;:]{1,39}[,:]", s[a:b])
        if intro and not re.search(
            r"\b(?:tal|quizas|no|si|cuando|antes|antes de|un|cada|todos|estas?|hoy|manana|tarde|noche)\b",
            intro[0],
        ):
            if any(
                infinitive(w) and w not in ("ver", "hacer", "favor", "ayer")
                for w in intro[0].rstrip(",:").split()
            ):
                break
            s = blank(s, a, a + intro.end())
            continue
        break
    a, b = bounds(s)
    word = s[a:b]
    if not 2 <= len(word) <= 84 or not LABEL.fullmatch(word) or "  " in word:
        return None
    if re.search(
        r"\b(?:y|que|q|pero|otra vez|tareas?|diario|pendiente|normal|tengo|entonces|hacerlo|eso|algo|este|todos|para que|dias?|minutos?|horas?)\b|(?:^| )(?:a|por|el|las?|de|del|al|en|para|con|un|una|los|cada|durante|unos|solo|por favor)$",
        word,
    ):
        return None
    if infinitive(word) and not word.startswith(
        ("saber ", "querer ", "poder ", "parecer ", "tener que ")
    ):
        return (a, b) if has_clock or explicit else None
    # Avoid prefix collisions in noun labels such as a music lesson
    # or a resit. Safety routing has already run on the complete input.
    noun = re.sub(
        r"\b(?:violin(?:es)?|violonchelos?|violas?|recuperacion(?:es)?)\b",
        "evento",
        word,
    )
    if not has_clock or BLOCK.search(noun) or HEAD.match(word):
        return None
    if (
        explicit
        or re.match(
            r"(?:firma|declaracion|acto|cita|vista) (?:ante|con|en) [a-z]+", word
        )
        or SAFE_MULTI.match(word)
        or " " not in word
        or re.match(r"[a-z]+ (?:de|con|del|al|en|para) ", word)
    ):
        return a, b
    return None


MINUTES = {
    **HOURS,
    "veinticinco": 25,
    "treinta": 30,
    "treinta y cinco": 35,
    "cuarenta": 40,
    "cuarenta y cinco": 45,
    "cincuenta": 50,
    "cincuenta y cinco": 55,
}
FRACTION = re.compile(
    r"\s+(y|menos)\s+("
    + "|".join(sorted(MINUTES, key=len, reverse=True))
    + r"|[0-5]?\d)(?!\w)(?!\s+(?:horas?|minutos?|veces|dias?|personas?))(?:\s+(de la (?:manana|tarde|noche|madrugada)|del mediodia))?"
)


def spoken_minutes(clock, n):
    """Expand ordinary additions and subtractions, keeping original offsets."""
    if clock.minute or clock.part or ":" in n[clock.source : clock.end]:
        return True
    m = FRACTION.match(n, clock.end)
    if not m:
        return True
    value = int(m[2]) if m[2].isdigit() else MINUTES[m[2]]
    if not 0 < value < 60:
        return False
    if m[1] == "menos":
        if value > 30:
            return False
        clock.hour = (clock.hour - 1) % 24
        value = 60 - value
    clock.minute = value
    clock.part = m[3] or ""
    clock.end = m.end()
    return True


def parse_clause(text, n, offset):
    n = omit_filler(n)
    if len(n) > 360 or re.search(r'[¿?«»"“”#/@=]', n) or REPORT.search(n):
        return None
    n, condition = extract_condition(n)
    if not n:
        return None
    n = corrected(n)
    # Corrections replace a single mention. Keep time ranges and competing
    # suggestions in the discourse model.
    seq = clocks(n)
    if len(seq) > 1:
        return None
    if not seq and re.search(r"\d+:\d+", n):
        return None
    if not (seq or condition):
        # Rescue unknown verbs only after a clear instruction. A role,
        # ordinary narrative or context hint is not an implicit schedule.
        if len(n) > 135 or not re.search(
            r"\b(?:tengo q(?:ue)?|tngo q|tendre que|he de|debo|necesito|recu[e]rdame|anota(?:me)?|apunta(?:me)?|ponme|me toca)\b",
            n,
        ):
            return None
        if re.search(
            r"\b(?:siempre|prefiero|preguntar|saber|hacerlo|descansar|solamente|tal|cuando|solo|porque|pensar|probar|sin fecha|resolver|mas tarde)\b",
            n,
        ):
            return None
    fields = {}
    ev = []
    choices = []
    if seq:
        c = seq[0]
        if not spoken_minutes(c, n):
            return None
        if re.search(r"\b(?:sobre|tipo)\b", n[c.start : c.end]):
            return None
        if c.revised:
            ev.append((c.start, c.source, "superseded_clock"))
        raw = n[c.source : c.end]
        choices = options(c, raw)
        # One o'clock minus a fraction denotes 12:xx in a 12-hour clock.
        # The unqualified phrase can also mean just after midnight.
        if c.hour == 0 and re.search(r"\b(?:1|una|uno) menos\b", raw):
            if not c.part and not c.marked:
                choices = [f"00:{c.minute:02}", f"12:{c.minute:02}"]
            elif "tarde" in c.part or "mediodia" in c.part:
                choices = [f"12:{c.minute:02}"]
            elif "noche" in c.part or "madrugada" in c.part:
                choices = [f"00:{c.minute:02}"]
        if not choices:
            return None
        if len(choices) == 1:
            fields["time"] = choices
        ev.append((c.source, c.end, "time" if len(choices) == 1 else "time_candidate"))
        n = blank(n, c.start, c.end)
    # 'La cancela' is a gate, unlike the imperative 'cancela el turno'.
    if DOUBT.search(re.sub(r"\b(la|una|esa|mi) cancela\b", r"\1 porton", n)):
        return None
    if not condition and re.search(r"\btendria que\b", n):
        return None
    dates = list(CALENDAR.finditer(n))
    if len(dates) > 1:
        return None
    if dates:
        day = dates[0]
        if day["date"]:
            fields["date"] = [text[offset + day.start() : offset + day.end()]]
            ev.append((*day.span(), "date"))
        else:
            weekly = bool(re.search(DAY, day[0]))
            fields["repeat"] = ["cada semana" if weekly else "todos los días"]
            if weekly:
                fields["days"] = [text[offset + day.start() : offset + day.end()]]
            ev.append((*day.span(), "repeat"))
        n = blank(n, *day.span())
    length = DURATION.search(n)
    if length:
        k = minutes(length["value"])
        if not k or k > 1440:
            return None
        fields["duration"] = [k]
        ev.append((*length.span(), "duration"))
        end = length.end()
        if length["lead"] == "dedicar" and n[end : end + 3] == " a ":
            end += 3
        n = blank(n, length.start(), end)
    name = simple_action(n, bool(seq))
    if not name:
        return None
    a, b = name
    if not (seq or condition) and (
        " " not in n[a:b]
        or not infinitive(n[a:b])
        or re.search(r"\b(?:las?|antes|por|a|del) \d", n[a:b])
    ):
        return None
    if not infinitive(n[a:b]) and re.search(r"\bvoy a\b", n[:a]):
        return None
    # Never join fragments separated by a removed time or condition.
    if any(x < b and y > a for x, y, _ in ev):
        return None
    state = "conditional" if condition else "possible" if len(choices) > 1 else "firm"
    row = record(
        text, a + offset, b + offset, state, fields, source_rule="spanish_clause"
    )
    if condition:
        left, right = condition
        row.update(
            condition=text[offset + left : offset + right],
            condition_source=[offset + left, offset + right],
        )
        ev.append((left, right, "condition"))
    if len(choices) > 1:
        row.update(
            short_clock=True,
            schedule_unresolved=True,
            clock_choices=choices,
            tentative_schedule={"time": choices},
        )
    for x, y, key in ev:
        add_e(row, text, offset + x, offset + y, key)
    return row


def share_scope(text, n, p):
    """Distribute only leading prerequisites and dates across a coordinated list."""
    rows = sorted(
        (r for k in ("tasks", "pending") for r in p[k] if r.get("source")),
        key=lambda r: r["source"][0],
    )
    for first, second in itertools.pairwise(rows):
        if (
            first.get("source_rule") != "spanish_clause"
            or second.get("source_rule") != "spanish_clause"
        ):
            continue
        if not first["fields"].get("time") or not second["fields"].get("time"):
            continue
        prev = max([first["source"][1]] + [e["source"][1] for e in first["evidence"]])
        following = min(
            [second["source"][0]] + [e["source"][0] for e in second["evidence"]]
        )
        gap = n[prev:following].strip(" ,")
        if not re.fullmatch(r"(?:y(?: luego| despues| tambien)?|luego|despues)", gap):
            continue
        for e in list(first["evidence"]):
            if e["source"][0] >= first["source"][0]:
                continue
            f = e["field"]
            if f == "condition" and not second.get("condition"):
                second.update(
                    state="conditional",
                    condition=first["condition"],
                    condition_source=e["source"][:],
                )
                if second in p["tasks"]:
                    p["tasks"].remove(second)
                    p["pending"].append(second)
            elif (
                f in ("date", "repeat")
                and not {"date", "days", "repeat"} & second["fields"].keys()
            ):
                for k in ("date", "days", "repeat"):
                    if k in first["fields"]:
                        second["fields"][k] = first["fields"][k][:]
            else:
                continue
            add_e(second, text, *e["source"], f)


# Spoken dictation sometimes inserts a full stop between a heading and
# its single action. Use tightly bounded forward attachment only.
DATE_HEADING = re.compile(
    r"\b(?:para )?(?P<date>pasado manana|manana|hoy|el " + DAY + r")"
    r"[, ]+(?:tengo|me queda|me falta|hay|solo tengo|tengo pendiente) "
    r"(?:una (?:cosa|tarea|gestion)|un (?:recado|asunto|encargo))(?: pendiente)?[.:]\s+"
)
ADDRESS = re.compile(
    r"(?:(?:muy )?buen(?:as|os dias)|estimad[oa](?: asistente)?|compa(?:dre|nero)?|vecin[oa]|"
    r"amig[oa]|hij[oa]|socio|crack|comp[iy]|miarma|colega|chaval|una cosa|antes de que se me pase|"
    r"perdona|quillo|oye|hola+|ey+|mira|a ver|dale|vale|pues|bueno|bro|anda|que tal|que pasa|eh|por favor)"
)


def bridge(n):
    for m in list(DATE_HEADING.finditer(n)):
        if n[: m.start()].strip() and n[: m.start()].rstrip()[-1] not in ".!?;":
            continue
        tail = re.split(r"[.!?;\n]", n[m.end() :], maxsplit=1)[0].strip()
        if not tail or not (INTENT.search(tail) or infinitive(tail)):
            continue
        times = clocks(tail)
        if len(times) != 1:
            continue
        suffix = blank(tail, times[0].start, times[0].end)
        if CALENDAR.search(suffix) or DOUBT.search(suffix):
            continue
        n = blank(n, m.end("date"), m.end())
    # A corrected clock followed by an isolated infinitive is one
    # instruction. Never consume a dated, negated or self-timed next action.
    for seq in clocks(corrected(n)):
        if not seq.revised:
            continue
        match = re.match(
            r"\s*[.:]+\s+(?P<action>[^.,;!?\n]{3,88})(?=$|[.!;\n])", n[seq.end :]
        )
        if not match:
            continue
        action = match["action"].strip()
        if (
            not infinitive(action)
            or not LABEL.fullmatch(action)
            or clocks(action)
            or DOUBT.search(action)
            or CALENDAR.search(action)
        ):
            continue
        lead = n[: seq.start]
        left = max(lead.rfind(x) for x in (".", ";", "!", "\n")) + 1
        address = lead[left:].strip(TRIM)
        if address and not all(
            ADDRESS.fullmatch(chunk.strip()) for chunk in address.split(",")
        ):
            continue
        n = blank(n, left, seq.start)
        n = blank(n, seq.end, seq.end + match.start("action"))
    return n


def refine(text, base):
    n = fold_offsets(text)
    if not n.strip() or len(n) > 4500:
        return base
    p = deepcopy(base)
    # A global opt-out at the end of a new message applies only to
    # proposals from this message, never to existing drafts.
    if re.search(
        r"(?:^|[,.!;]\s*|\bpero )(?:por ahora |de momento )?no (?:me )?(?:apuntes|pongas|anotes|agendes|guardes|anadas) (?:nada|ninguna tarea)(?: (?:de esto|de eso|por ahora|de momento))?[ !,.]*$",
        n,
    ) and not re.search(r'[«»"“”]', n):
        for key in GROUPS:
            p[key] = []
        return p

    def local(a, b):
        return [
            (group, r)
            for group in GROUPS
            for r in p.get(group, [])
            if r.get("source") and a <= r["source"][0] < b
        ]

    # Ignore the cited text only. A real request after the quote remains available.
    for q in QUOTE.finditer(n):
        if META.search(n[max(0, q.start() - 105) : q.end() + 70]):
            for group, row in local(q.start(), q.end()):
                p[group].remove(row)
            n = blank(n, q.start(), q.end())
    n = bridge(n)
    changed = False
    previous_end = -1
    veto = False
    for start, end in scope(n):
        fragment = n[start:end]
        if not fragment.strip(TRIM):
            continue
        old = local(start, end)
        linked = previous_end >= 0 and not re.search(r"[.;!\n]", n[previous_end:start])
        previous_end = end
        # A coordinated bare infinitive can share the previous exclusion.
        # An explicit new intention or a sentence boundary stops its scope.
        if (
            veto
            and linked
            and not INTENT.search(fragment)
            and not re.search(
                r"\b(?:pero|en cambio|si que|aunque|salvo|excepto|eso)\b", fragment
            )
        ):
            for group, r in old:
                p[group].remove(r)
            continue
        veto = False
        # A description of a shift that already changed or a journey
        # under way is background, not a new unplanned recurring event.
        if (
            re.match(
                r"\s*(?:me (?:han (?:movido|cambiado|retrasado|adelantado)|cambiaron|movieron|retrasaron|adelantaron)|(?:ya )?(?:estoy|voy|ando) (?:yendo|saliendo|llegando|entrando|volviendo))\b",
                fragment,
            )
            and not clocks(fragment)
            and not INTENT.search(fragment)
        ):
            for group, r in old:
                if group == "habits" and not r["fields"]:
                    p[group].remove(r)
            continue
        report = re.search(
            r"\b(?:(?:(?:me )?(?:dice|dijo|ha dicho|han dicho|escribio|comento|conto|dijeron)(?: [a-z]+){0,3} que)|es (?:solo )?un ejemplo|ejemplo\s*:|a modo de ejemplo|supongamos que|imagina que)",
            fragment,
        )
        if (
            report
            and not INTENT.search(fragment[: report.start()])
            and not re.search(
                r"\b(?:apuntame|apunta|anota|anotame|recuerdame|ponme|sin embargo|pero yo)\b",
                fragment[report.end() :],
            )
        ):
            for group, r in old:
                p[group].remove(r)
            continue
        if (
            re.search(
                r"\b(?:esta|estara|estaba|sigue|seguira) (?:abiert[oa]|cerrad[oa]|agotad[oa]|bloquead[oa]|cerrad[ao]s)\b",
                fragment,
            )
            and not INTENT.search(fragment)
            and not IF.search(fragment)
        ):
            for group, r in old:
                p[group].remove(r)
            continue
        # An unqualified request to organise the agenda is metaconversation.
        if (
            re.fullmatch(
                r"\s*(?:yo )?(?:quiero |necesito |vamos a )(?:organizar|ordenar|planificar) (?:los pendientes|mis tareas|la agenda|mi dia)\s*",
                fragment,
            )
            and end < len(n) - 1
        ):
            for group, r in old:
                p[group].remove(r)
            continue
        if (
            re.fullmatch(
                r"\s*para (?:organizar|planificar) (?:el dia|la jornada|la semana|mi agenda|mis tareas)\s*",
                fragment,
            )
            and end < len(n) - 1
        ):
            for group, row in old:
                p[group].remove(row)
            continue
        negative = NEGATIVE.search(fragment) or re.match(
            r"\s*no\s+(?=[a-z]+(?:ar|er|ir)\b)", fragment
        )
        if negative:
            before = fragment[: negative.start()]
            after = omit_filler(fragment[negative.end() :])
            # Do not let a veto remove an unrelated affirmative action.
            mixed = (
                INTENT.search(before)
                or re.search(
                    r"\b(?:pero|salvo|excepto|en cambio|y si|si que|mejor)\b", after
                )
                or len(clocks(fragment)) > 1
            )
            if (
                not mixed
                and len(old) <= 1
                and len(fragment) < 145
                and not re.search(r"\b(?:y|luego|despues|tambien|ademas|pero)\b", after)
            ):
                for group, row in old:
                    p[group].remove(row)
                veto = not re.search(r"\b(?:eso|esto|otro|aquello)\b", after)
            continue
        row = parse_clause(text, fragment, start)
        if not row:
            continue
        if (
            not row["fields"]
            and not (row.get("condition") or row.get("short_clock"))
            and (old or len(n) > 150)
        ):
            continue
        if (
            row.get("source")
            and not row.get("condition")
            and re.search(
                r"\b(?:quizas?|igual|no se|tal vez|no estoy seguro|puede que|a lo mejor)\b",
                omit_filler(fragment),
            )
        ):
            continue
        # A previous analysis may contain a relationship extending outside
        # this clause. Keep the richer interpretation whenever that happens.
        preamble = omit_filler(fragment)
        if len(old) > 1:
            redundant = [
                (g, r)
                for g, r in old
                if not preamble[r["source"][0] - start : r["source"][1] - start].strip(
                    TRIM
                )
                or any(
                    e["field"] in ("superseded_clock", "duration")
                    and e["source"][0] <= r["source"][0] < e["source"][1]
                    for e in row["evidence"]
                )
            ]
            if len(old) - len(redundant) > 1:
                continue
        if any(
            r.get(k)
            for _, r in old
            for k in (
                "alternatives",
                "alternative_object",
                "relative_to",
                "completed_occurrence",
                "reference",
                "method_options",
                "sequence_duration",
                "activity_link",
            )
        ):
            continue
        if any(
            r["source"][1] > end
            and n[end : r["source"][1]].strip(TRIM) not in ("", "y", "pero", "luego")
            for _, r in old
        ):
            continue
        if any(
            r.get("fields", {}).get(k) and k not in row["fields"]
            for _, r in old
            for k in ("duration", "time_window", "end_time")
        ):
            continue
        if not (row["fields"].get("date") or row["fields"].get("repeat")):
            # Keep a schedule inherited from a previous clause, but never read
            # 'de la mañana' as tomorrow or a parenthetical as a calendar date.
            inherited = any(
                r["fields"].get(k) for _, r in old for k in ("date", "days", "repeat")
            )
            if inherited and not re.search(
                r"\b(?:de la manana|(?:q|que) hoy)\b", fragment
            ):
                continue
        if any(
            r.get("condition")
            and not row.get("condition")
            and str(r["condition"]).lower().strip(" ,.")
            not in (
                "si puedes",
                "si te parece",
                "si haces el favor",
                "si no te importa",
                "si no es molestia",
                "si es posible",
                "si es tan amable",
            )
            for _, r in old
        ):
            continue
        # The model can mistake the object of "he de" for an edit, or
        # misread "menos cuarto" as a veto. Only recover precisely the same
        # span when this clause itself contains no edit, exclusion or doubt.
        aux = [
            (k, q)
            for k in ("modifications", "excluded", "preferences")
            for q in p.get(k, [])
            if q.get("source") and start <= q["source"][0] < end
        ]
        if aux:
            if any(
                not (
                    q["source"][0] < row["source"][1]
                    and row["source"][0] < q["source"][1]
                )
                and preamble[q["source"][0] - start : q["source"][1] - start].strip(
                    TRIM
                )
                and not INTENT.fullmatch(fold_offsets(q["title"]).strip())
                and not any(
                    ev["field"] in ("superseded_clock", "duration")
                    and ev["source"][0] <= q["source"][0] < ev["source"][1]
                    for ev in row["evidence"]
                )
                for k, q in aux
            ):
                continue
            if re.search(
                r"\b(?:preferir|prefiero|exclu\w+|ni|tampoco|excepto|nunca|jamas|quita|quitar de|sin|anular|cancelar|borrar|mover|posponer|aplazar|dejar de|cambiar (?:la )?hora|no (?:quiero|me|anotes|anadas|hace))\b",
                preamble,
            ):
                continue
            if (
                any(k == "modifications" for k, q in aux)
                and not INTENT.search(fragment)
                and not re.search(
                    r"\b(?:lo primero|lo ultimo|menos cuarto|y media|y cuarto)\b",
                    fragment,
                )
            ):
                continue
            for k, q in aux:
                p[k].remove(q)
        changed = True
        for group, r in old:
            p[group].remove(r)
        p["tasks" if row["state"] == "firm" else "pending"].append(row)
    if changed:
        share_scope(text, n, p)
        for group in GROUPS:
            p[group].sort(key=lambda r: r.get("source") or [len(text)])
    return p
