"""Generate compact offline dictionary. Derived from Spanish Wiktionary via Kaikki, CC BY-SA 4.0."""

import json, re, sqlite3, gzip, sys, unicodedata


def key(w):
    return unicodedata.normalize("NFC", w.lower()).translate(
        str.maketrans("áéíóúü", "aeiouu")
    )


def generate(src, dest):
    db = sqlite3.connect(dest)
    db.executescript("""pragma journal_mode=off;pragma synchronous=off;
 create table entries(k text primary key,w text,p text,g text) without rowid;
 create table verbs(k text primary key,w text) without rowid;""")
    with gzip.open(src, "rt") as f:
        for line in f:
            a = json.loads(line)
            w = a.get("word", "")
            p = a.get("pos", "")
            if (
                a.get("lang_code") != "es"
                or not re.fullmatch(r"[a-zñáéíóúü]+(?:[- ][a-zñáéíóúü]+){0,5}", w)
                or len(w) > 55
            ):
                continue
            senses = [
                s
                for s in a.get("senses", [])
                if s.get("glosses") and not s.get("form_of")
            ]
            if not senses:
                continue
            g = next(
                (
                    x["glosses"][-1]
                    for x in senses
                    if len(x["glosses"][-1]) < 360
                    and not {"archaic", "obsolete"} & set(x.get("tags", []))
                ),
                None,
            )
            if not g:
                continue
            db.execute(
                "insert or ignore into entries values(?,?,?,?)", (key(w), w, p, g)
            )
            if p == "verb":
                db.executemany(
                    "insert or ignore into verbs values(?,?)",
                    (
                        (key(x["form"]), w)
                        for x in a.get("forms", [])
                        if re.fullmatch("[a-zñáéíóúü]+", x.get("form", ""))
                    ),
                )
    db.commit()
    db.execute("vacuum")
    for t in ["entries", "verbs"]:
        print(t, db.execute("select count(*) from " + t).fetchone())
    db.close()


if __name__ == "__main__":
    generate(*sys.argv[1:])
