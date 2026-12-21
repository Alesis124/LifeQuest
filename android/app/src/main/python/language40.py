"""Locally indexed Spanish, phrase equivalences and an optional semantic search."""

import gzip, json, re, sqlite3, unicodedata
from functools import lru_cache
from pathlib import Path
from urllib.parse import quote
import numpy as np
from text_features import norm

from pack_path import ROOT


def key(s):
    return unicodedata.normalize("NFC", s.lower()).translate(
        str.maketrans("áéíóúü", "aeiouu")
    )


def lookup(word, verb=False):
    k = key(word.strip())
    if not k or len(k) > 62:
        return None
    db = sqlite3.connect(
        (ROOT / "es40.sqlite").resolve().as_uri() + "?mode=ro&immutable=1", uri=True
    )
    try:
        row = (
            None
            if verb
            else db.execute("select w,p,g from entries where k=?", (k,)).fetchone()
        )
        if not row:
            form = db.execute("select w from verbs where k=?", (k,)).fetchone()
            if form:
                row = db.execute(
                    "select w,p,g from entries where k=?", (key(form[0]),)
                ).fetchone()
        return row
    finally:
        db.close()


GLOSS = {
    "escampar": "Dejar de llover.",
    "currar": "Trabajar.",
    "apañar": "Arreglar algo o encontrar una solución con lo que se tiene a mano.",
    "rasca": "Frío intenso, en uso coloquial.",
    "birra": "Cerveza, en lenguaje coloquial.",
    "chamba": "Trabajo o empleo, en varios países de América.",
}
PHRASES = {
    "dar un repaso a": "repasar",
    "dar un repaso al": "repasar el",
    "darle un repaso a": "repasar",
    "darle un repaso al": "repasar el",
    "echar un cable a": "ayudar a",
    "echarle un cable a": "ayudar a",
    "echarle una mano a": "ayudar a",
    "hacer un mandaíllo": "hacer un recado",
    "hacer los mandaos": "hacer los recados",
    "hacer los mandados": "hacer los recados",
    "hacer la despensa": "hacer la compra",
    "hacer la compra del mes": "comprar lo necesario para el mes",
    "ponerme con los apuntes": "estudiar los apuntes",
    "darle caña al temario": "estudiar el temario",
    "pegarle un vistazo al": "revisar el",
    "pegarle un vistazo a": "revisar",
    "ir a por la compra": "recoger la compra",
    "darle un agua a los tomates": "regar las tomateras",
    "echarles agua a las matas": "regar las plantas",
    "echar un riego al huerto": "regar el huerto",
    "dar un riego a los tomates": "regar las tomateras",
    "ir a la botica": "ir a la farmacia",
    "pasar por la botica": "ir a la farmacia",
    "hacer un avío": "hacer un recado",
    "apañar la bici": "arreglar la bicicleta",
    "meter la ropa en la lavadora": "poner la lavadora",
    "darle un fregado al suelo": "fregar el suelo",
    "hacer el mandado": "hacer el recado",
    "poner orden en el cuarto": "ordenar el cuarto",
    "dar una vuelta con el perro": "pasear al perro",
    "bajar al peludo": "pasear al perro",
    "bajar al chucho": "pasear al perro",
    "sacar al lomito": "pasear al perro",
    "hacer una llamada a": "llamar a",
    "dar un telefonazo a": "llamar a",
    "echar una firma en": "firmar",
    "dar curso a la solicitud": "tramitar la solicitud",
    "cursar la solicitud": "tramitar la solicitud",
    "formalizar la matrícula": "hacer la matrícula",
    "proceder al envío de": "enviar",
    "remitir el escrito": "enviar el escrito",
    "poner al día el correo": "revisar el correo pendiente",
    "contestar los mails": "responder los correos",
    "coger el metro": "tomar el metro",
    "coger la guagua": "tomar el autobús",
    "pillar la guagua": "tomar el autobús",
    "tomar el colectivo": "tomar el autobús",
    "ir al tajo": "ir al trabajo",
    "hacer la tarea de clase": "hacer los deberes",
    "darle al gym": "entrenar en el gimnasio",
    "hacer un poco de cardio": "hacer ejercicio cardiovascular",
    "pegarme una ducha": "ducharme",
    "poner a cargar el móvil": "cargar el móvil",
    "poner a cargar el celu": "cargar el teléfono",
    "poner a cargar los cascos": "cargar los auriculares",
    "enchufar el portátil": "conectar el portátil a la corriente",

    "echarle un ojo al": "revisar el",
    "echar un ojo al": "revisar el",
    "echarle un vistazo al": "revisar el",
    "echar un vistazo al": "revisar el",
    "pegarle un repaso al": "repasar el",
    "darle un agua a los tiestos": "regar las macetas",
    "darle un agua a las matas": "regar las plantas",
    "darle un agua a las macetas": "regar las macetas",
    "darle un agua al coche": "lavar el coche",
    "darle un agua a la ropa": "lavar la ropa",
    "hincar los codos": "estudiar",
    "chapar los apuntes": "estudiar los apuntes",
    "ponerme a chapar": "estudiar",
    "darle caña a los apuntes": "repasar los apuntes",
    "pegarle un repaso a": "repasar",
    "echar un ojo a": "revisar",
    "echarle un ojo a": "revisar",
    "echarle un vistazo a": "revisar",
    "echar un vistazo a": "revisar",
    "darle un tiento a": "probar",
    "pegar un toque a": "llamar a",
    "dar un toque a": "llamar a",
    "pegarle un toque a": "llamar a",
    "darle un toque a": "llamar a",
    "pegar un telefonazo a": "llamar a",
    "echar una mano a": "ayudar a",
    "arrimar el hombro": "ayudar",
    "hacer un mandao": "hacer un recado",
    "hacer la compra": "hacer la compra",
    "pasarme por el súper": "ir al supermercado",
    "ir al súper": "ir al supermercado",
    "bajar al súper": "ir al supermercado",
    "ir a por el pan": "comprar pan",
    "ir a por leche": "comprar leche",
    "ir al gym": "ir al gimnasio",
    "ir al gim": "ir al gimnasio",
    "ir al gymnasio": "ir al gimnasio",
    "dar un garbeo": "dar un paseo",
    "echar una caminata": "caminar",
    "sacar al firulais": "pasear al perro",
    "sacar al peludo": "pasear al perro",
    "sacar al chucho": "pasear al perro",
    "sacar al can": "pasear al perro",
    "bajar al perro": "pasear al perro",
    "dar de comer al michi": "dar de comer al gato",
    "darle de comer al michi": "dar de comer al gato",
    "hacer la colada": "lavar la ropa",
    "poner una colada": "poner una lavadora",
    "fregar los cacharros": "lavar los platos",
    "fregar la loza": "lavar los platos",
    "lavar los trastes": "lavar los platos",
    "recoger el cuarto": "ordenar el cuarto",
    "darle una vuelta al cuarto": "ordenar el cuarto",
    "pasar la mopa": "pasar la mopa",
    "darle agua a las matas": "regar las plantas",
    "echar agua a las macetas": "regar las macetas",
    "regar los tiestos": "regar las macetas",
    "aventarme la tarea": "hacer los deberes",
    "preparar el papeo": "preparar la comida",
    "hacer la manduca": "preparar la comida",
    "hacer de comer": "preparar la comida",
    "preparar el almuerzo": "preparar el almuerzo",
    "ponerme a currar": "trabajar",
    "ir al curro": "ir al trabajo",
    "ir a la chamba": "ir al trabajo",
    "ir al laburo": "ir al trabajo",
    "ir a la pega": "ir al trabajo",
    "pillar el bus": "coger el autobús",
    "pillar el tren": "coger el tren",
    "tomar el bondi": "coger el autobús",
    "echar gasolina": "repostar gasolina",
    "poner el móvil a cargar": "cargar el móvil",
    "enchufar el móvil": "cargar el móvil",
    "pedir turno con": "pedir cita con",
    "sacar cita con": "pedir cita con",
}
BLOCK = re.compile(
    r"\b(?:no|ni|si|nunca|sin|a veces|cuando|antes|despues|igual|aunque|pero|excepto|salvo|quiza|ojala|manana|hoy|ayer|pasado|cada|diario|lunes|martes|miercoles|jueves|viernes|sabado|domingo|hasta|horas?|dias?|minutos?|tarde|noche|cancelar|borrar|eliminar|confirmar|descartar|ignorar|tengo que|quiero|hacerme dano|morir)\b|pastill|medicaci|medicament|dosis|insulin|inyec|suicid|autolesi|matar|cortarme|ahorcar|jarabe"
)


def valid_alias(a, b):
    if not all(
        isinstance(s, str)
        and re.fullmatch(r"[a-záéíóúñü]+(?:[- ][a-záéíóúñü]+)*", s)
        and 3 <= len(s) <= 62
        and not BLOCK.search(norm(s))
        for s in (a, b)
    ):
        return False
    return norm(a) != norm(b) and bool(
        re.match(r"^(?:ir|[a-z]+(?:ar|er|ir))(?:me|se|lo|la|le)?\b", norm(b))
    )


def definition(word, aliases):
    w = key(word)
    for k, v in {**GLOSS, **PHRASES, **aliases}.items():
        if key(k) == w:
            return (
                "«"
                + word
                + "» en "
                + ("tus expresiones" if k in aliases else "el glosario local")
                + " significa «"
                + v.rstrip(".")
                + "»."
            )
    row = lookup(word)
    if not row:
        return f"No encuentro «{word}» en el diccionario local. Si es una forma tuya de nombrar una tarea, puedes añadirla en Mis expresiones."
    return (
        f"{row[0].capitalize()} · {row[2]}\n\nWikcionario en español · CC BY-SA 4.0\nhttps://es.wiktionary.org/wiki/"
        + quote(row[0].replace(" ", "_"))
    )


@lru_cache(maxsize=1)
def vocabulary():
    with gzip.open(ROOT / "vocab40.gz", "rt") as f:
        return {w: (i, s) for w, i, s in json.load(f)}


def encode_sentence(text):
    """Unigram maximum-score segmentation on the Latin subset of XLM-R."""
    vocab = vocabulary()
    ids = [0]
    for word in unicodedata.normalize("NFKC", text[:640]).split():
        w = "▁" + word[:128]
        n = len(w)
        paths = [None] * (n + 1)
        paths[0] = (0.0, 0, 0)
        for i in range(n):
            base = paths[i][0]
            for j in range(i + 1, min(n, i + 32) + 1):
                hit = vocab.get(w[i:j])
                if hit is None and j != i + 1:
                    continue
                idx, score = hit or (3, -30.0)
                if paths[j] is None or base + score > paths[j][0]:
                    paths[j] = (base + score, i, idx)
        tok = []
        while n:
            _, n, idx = paths[n]
            tok.append(idx)
        ids.extend(reversed(tok))
        if len(ids) >= 127:
            break
    return ids[:127] + [2]


BANK = """regar las plantas|pasear al perro|dar de comer al gato|comprar pan|preparar la comida|hacer la compra|llamar por teléfono|ir al gimnasio|estudiar|repasar apuntes|ir a clase|entrenar|salir a correr|salir a caminar|hacer ejercicio|poner una lavadora|tender la ropa|planchar la ropa|lavar los platos|barrer el suelo|ordenar la habitación|limpiar la cocina|sacar la basura|ir al trabajo|responder correos|preparar un informe|revisar documentos|enviar un mensaje|pedir cita|recoger un paquete|cargar el móvil|hacer los deberes|reparar la bicicleta|pagar facturas|organizar archivos|hacer la cama|pasear|limpiar el coche|cuidar el huerto|preparar la cena|recoger a los niños|leer un libro|practicar inglés|hacer una transferencia|comprar fruta|ir al supermercado|lavar el coche|cambiar las sábanas|hacer una llamada|llevar el coche al taller|dar de comer al perro|cocinar|preparar una presentación|ir a la biblioteca|sacar al perro|preparar la mochila""".split(
    "|"
)


def vector(backend, text):
    if backend is None:
        return None
    try:
        result = np.asarray(
            list(backend.embed(",".join(map(str, encode_sentence(text.lower()))))),
            dtype=np.float32,
        )
        if result.shape == (384,) and np.isfinite(result).all():
            return result
    except Exception:
        pass
    return None


def nearest(backend, text):
    v = vector(backend, text)
    if v is None:
        return None
    scores = np.load(ROOT / "meanings40.npy", allow_pickle=False) @ v
    i = int(scores.argmax())
    return BANK[i] if scores[i] >= 0.60 else None


TOPICS = {
    "deporte": "gimnasio correr deporte piscina piscina natación fútbol ejercicio bici bicicleta andar caminar entrenar pesas entrenamiento gimnasia baloncesto deporte pádel tenis crossfit",
    "estudios": "clase exámenes examen biblioteca apuntes repasar estudiar deberes universidad temario repaso",
    "mascotas": "gato gata perro perra veterinario mascota pienso pasear correa",
    "cocina": "comer merienda cocinar comida desayuno cena platos cocinar almuerzo",
    "casa": "cuarto baño limpieza fregar planchar aspiradora limpiar tender lavadora basura ropa platos barrer cama",
    "trabajo": "informe presupuesto oficina reunión contrato equipo cliente correo factura trabajo proyecto",
    "compras": "compra súper supermercado comprar mercado tienda frutería farmacia recado",
    "jardín": "plantas regar jardín huerto macetas tomates flores árboles poda olivos",
}


def search(backend, query, rows):
    if not rows:
        return "Todavía no hay propuestas en el borrador."
    query = key(query.strip()).strip(".?!")
    words = next(
        (
            key(t).split()
            for k, t in TOPICS.items()
            if query == key(k) or query in key(t).split()
        ),
        [],
    )
    v = vector(backend, query)
    scores = []
    for row in rows[:50]:
        name = row["title"]
        rep = vector(backend, name) if v is not None else None
        score = float(rep @ v) if rep is not None else 0
        if words and set(words).intersection(re.findall(r"\w+", key(name))):
            score = max(score, 0.90)
        if query in key(name):
            score = 1.0
        if score > 0.44:
            scores.append((score, name))
    if not scores:
        return (
            "No encuentro una coincidencia clara. Prueba con otra palabra."
            if v is not None
            else "La búsqueda por significado no está disponible. Prueba con una palabra del título."
        )
    threshold = max(x[0] for x in scores) - 0.14
    scores = [x for x in scores if x[0] >= threshold]
    return "En tu borrador he encontrado\n" + "\n".join(
        "• " + name for _, name in sorted(scores, reverse=True)[:3]
    )
