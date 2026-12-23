"""Literal, opt-in personal lexicon for the offline assistant."""

import re
import unicodedata
from functools import lru_cache
from language40 import BLOCK, key, lookup
from frases43 import TAREAS

def reindex_language():
    global CATALOG_KEYS
    CATALOG_KEYS = frozenset(key(word) for word in TAREAS)


reindex_language()
from text_features import norm
from scoped import fold_offsets

WORDS = re.compile(r"[a-záéíóúüñ]+(?:[ -][a-záéíóúüñ]+)*")
RESTRICTED = re.compile(
    r"\b(?:ni|y|o|tampoco|jamas|menos|luego|despues|solo|antes|durante|anoche|diaria(?:mente)?|semanas?|mes(?:es)?|aprobar|quiza[s]?|tal vez|a lo mejor|"
    r"nada|nadie|todavia|aun|ya|tengo|quiero|necesito|debo|dejar de|quitame|apunt(?:a|ar|ame|alo|ala)|anot(?:a|ar|ame|es)|olvida\w*|recordar|recuerda\w*|"
    r"ignor\w*|cancela\w*|elimina\w*|borra\w*|confirma\w*|descarta\w*|agend\w*|crea\w*|modifica\w*|guarda\w*|deshaz|mueve\w*|ponme|"
    r"ponlo|ponla|siempre|cada|a las? (?:una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)|"
    r"inyeccion|medicina|farmaco|capsulas?|comprimidos?|antibiotico|tratamiento|mg|miligramos?|suicid\w*|lesionarme|quitarme la vida|herirme)\b"
)
RESERVED = set(
    "una unos unas con por que donde como para las los del muy son algo vale bien ahi asi dos tres cuatro cinco seis siete ocho nueve diez once doce mejor hacer tener estar ir ser dar poder deber tarea tareas todo todos todas".split()
)
ACTION = re.compile(r"(?:ir|[a-z]+(?:ar|er|ir))(?:me|se|lo|la|le|les|los|las)?\b")
TERM = re.compile(
    r"(?:el|la|los|las|un|una|unos|unas|mi|mis|nuestro|nuestra) [\wáéíóúüñ -]+"
)


@lru_cache(maxsize=512)
def known(word):
    # The compact offline dictionary contains lemmas.
    candidates = [word]
    if len(word) >= 5 and word.endswith("s"):
        candidates.append(word[:-1])
        if word.endswith("es"):
            candidates.append(word[:-2])
        if word.endswith("ces"):
            candidates.append(word[:-3] + "z")
    for ending in ("itas", "itos", "illos", "illas", "ito", "ita", "illo", "illa"):
        if word.endswith(ending) and len(word) - len(ending) >= 3:
            stem = word[: -len(ending)]
            candidates.extend((stem + ending.rstrip("s")[-1], stem))
    return any(lookup(x) for x in candidates)


def canonical(s):
    if not isinstance(s, str):
        return ""
    return " ".join(unicodedata.normalize("NFC", s.lower()).split())


def safe(s):
    if not isinstance(s, str) or not 3 <= len(s) <= 62 or not WORDS.fullmatch(s):
        return False
    n = norm(s)
    if re.fullmatch(
        r"(?:(?:hacer|preparar|ir a|ponerme con) )?(?:lo de siempre|(?:la|el) de siempre)",
        n,
    ):
        return True
    return not (BLOCK.search(n) or RESTRICTED.search(n) or n in RESERVED)


def valid(a, b):
    if not (safe(b) and (safe(a) or (isinstance(a, str) and key(a) in CATALOG_KEYS))):
        return False
    if key(a) in key(b) and re.search(r"\b" + re.escape(key(a)) + r"\b", key(b)):
        return False
    n = norm(b)
    if "de siempre" in n or n.startswith(
        ("me ", "se ", "te ", "eso ", "esto ", "es ", "puedo ")
    ):
        return False
    return bool(ACTION.match(n) or TERM.fullmatch(b) or (" " not in b and known(b)))


def normalized_map(entries, *, strict=True, stored=None):
    if not isinstance(entries, dict):
        return None if strict else {}
    result = {}
    seen = set()
    for a, b in entries.items():
        a, b = canonical(a), canonical(b)
        # Only a pair already validated and read from SQLite can skip revalidation.
        unchanged = stored is not None and stored.get(a) == b and a and b
        if key(a) in seen or (not unchanged and not valid(a, b)):
            if strict:
                return None
            continue
        result[a] = b
        seen.add(key(a))
    return result


def same(words, phrase):
    if phrase in words:
        return phrase
    folded = key(phrase)
    return next((a for a in words if key(a) == folded), None)


def meaning_for(words, phrase):
    return words.get(same(words, phrase))


# Whole tokens preserve offsets even with tabs and decomposed accents.
_TOKEN = re.compile(r"[\w\u0300-\u036f]+|[ \t]+|.", re.S)


class PhraseIndex:
    """Longest non-overlapping phrase. No large generated regular expression."""

    def __init__(self, words):
        self.root = {}
        for a, b in words.items():
            node = self.root
            for part in _TOKEN.findall(key(a)):
                node = node.setdefault(part, {})
            node[None] = a, b

    def find(self, text):
        parts = [
            (" " if m[0][0] in " \t" else key(m[0]), m.start(), m.end())
            for m in _TOKEN.finditer(text)
        ]
        i = 0
        while i < len(parts):
            node = self.root
            best = None
            j = i
            while j < len(parts):
                node = node.get(parts[j][0])
                if node is None:
                    break
                j += 1
                if None in node:
                    best = j, node[None]
            if best:
                end, (a, b) = best
                yield parts[i][1], parts[end - 1][2], a, b
                i = end
            else:
                i += 1


def spans(text, words):
    if words:
        yield from (
            words if isinstance(words, PhraseIndex) else PhraseIndex(words)
        ).find(text)


def expand(text, aliases):
    """Match whole tokens once. An object cannot inject a second command."""
    if not aliases:
        return
    folded = fold_offsets(text)
    previous = 0
    for start, end, a, b in spans(text, aliases):
        if ACTION.match(norm(b)) and not ACTION.match(norm(a)):
            frame = (
                r"(?:ponerme en|me pongo en|me meto en|entrar en|entro en|activar|activo|hacer)(?: el)? "
                if key(a).startswith("modo ")
                else r"(?:hacer|hago|ponerme con)(?: el| la| los| las| un| una)? "
            )
            wrapper = re.search(r"\b" + frame + r"$", folded[previous:start])
            if wrapper:
                start = previous + wrapper.start()
        previous = end
        prior = folded[max(0, start - 48) : start].rstrip()
        if ACTION.match(norm(b)) and re.search(
            r"\b(?:comprar|traer|llevar|visitar|llamar a|para|sobre|hablar de|buscar|ver|de|del|con|mi|mis|el|la|los|las|un|una)$",
            prior,
        ):
            continue
        if (
            not ACTION.match(norm(b))
            and TERM.fullmatch(b)
            and re.search(r"\b(?:mi|mis|el|la|los|las|un|una|al|del)$", prior)
        ):
            b = b.split(" ", 1)[1]
        yield start, end, a, b


QUOTES = " «»“”\"'.,"


def instruction(text):
    if len(text) > 220 or re.search(r"[?¿!\n;]", text):
        return
    t = canonical(text).strip(" .")
    n = norm(t)
    forms = [
        r"(?:(?:oye|mira|pues|vale|bueno|recuerda que|aprende que|para mi|en mi casa)[, ]+)*(?:cuando (?:te )?dig[oa]|al decir|si (?:te )?digo|con|cuando hablo de) (.+?)[, ]+(?:lo que )?(?:quiero decir|me refiero a|significa|es|entiende|quiero que entiendas)(?: es| que tengo que| que debo)? (.+)",
        r"(?:(?:para mi|en mi casa|recuerda que|aprende que|aqui)[, ]+)*(.+?) (?:significa|quiere decir|es mi forma de decir) (.+)",
        r"(?:para mi|en mi casa)[, ]+(.+?) es (.+)",
        r"(?:aprende|recuerda|guarda la expresion)[: ]+(.+?)\s*=\s*(.+)",
    ]
    for pattern in forms:
        match = re.fullmatch(pattern, n)
        if match:
            a, b = [t[slice(*match.span(i))].strip(QUOTES) for i in (1, 2)]
            if norm(a).startswith(
                ("que ", "dime ", "sabes ", "explicame ", "me dijo ", "me dijeron ")
            ):
                return
            return a, b


def response_meaning(text, alias):
    t = canonical(text).strip(" .")
    short = re.sub(r"^(?:hacer|preparar|dar|poner|echar) ", "", norm(alias))
    repeated = re.match(
        r"^(?:(?:pues|mira|para mi)[, ]+)*(?:"
        + re.escape(norm(alias))
        + "|"
        + re.escape(short)
        + r") (?:es|son|seria|quiere decir|significa) ",
        norm(t),
    )
    if repeated:
        t = t[repeated.end() :]
    prefix = re.match(
        r"^(?:(?:pues|bueno|a ver|vale|osea|o sea|para mi|mira|eso|basicamente)[, ]+)*(?:es decir|significa|quiero decir|me refiero a|me referia a|seria|son|es|se trata de|eso es|viene a ser|lo que quiero decir es|es como)\s+",
        norm(t),
    )
    if prefix:
        t = t[prefix.end() :]
        extra = re.match(
            r"^(?:(?:que )?(?:tengo que|debo|hay que|suelo|voy a|me toca|necesito)|(?:para mi )?es|como) +",
            norm(t),
        )
        if extra:
            t = t[extra.end() :]
    return t.strip(QUOTES)


def marker(text):
    return key(canonical(text)).strip(" .!¡")


REMEMBER = {
    "recordar",
    "recuerdalo",
    "guardar expresion",
    "guardalo",
    "aprendelo",
    "si, recuerdalo",
    "si recuerdalo",
    "si, por favor",
    "si, aprendelo",
    "recuerdalo por favor",
    "si guardalo",
    "si, guardalo",
    "guardar",
    "si, quiero que lo recuerdes",
    "recuerda esa expresion",
}
ONCE = {
    "solo esta vez",
    "usalo una vez",
    "solo ahora",
    "usalo solo esta vez",
    "una vez",
}
CANCEL = {
    "cancelar",
    "cancela",
    "no",
    "olvidalo",
    "olvida eso",
    "no lo guardes",
    "no lo recuerdes",
    "no quiero guardarlo",
    "no quiero guardar eso",
    "dejalo",
    "paso",
    "omitir",
    "no me lo apuntes",
    "no lo apuntes",
    "mejor no",
    "no hace falta",
}
AS_IS = {
    "tal cual",
    "dejar tal cual",
    "apuntalo tal cual",
    "dejalo tal cual",
    "usar tal cual",
}
