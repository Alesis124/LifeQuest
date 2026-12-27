"""Android JSON adapter. It has no reference to the real task database."""

import os

# A single worker handles commands. Avoid creating a thread pool for every tiny matrix.
os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")
os.environ.setdefault("OMP_NUM_THREADS", "1")
import json, sqlite3
from datetime import date
from pathlib import Path
from functools import lru_cache
import re
from integration14 import (
    MobileService38,
    IntegrationError,
    encode,
    ensure_uid,
    checksum,
)
from planning40 import Assistant40, runtime
from assistant41 import Assistant41, human_reply
from language40 import nearest
from expressions42 import normalized_map, valid, canonical
from assistant42 import Assistant42, summarize
from frases43 import SECCIONES
from giros43 import GIROS
import language_pack
import rust45
from text_features import norm


class MobileService40(MobileService38):
    assistant_class = Assistant40

    def view(self, a, row, revision):
        v = super().view(a, row, revision)
        v["engine_version"] = 40
        if not revision:
            v["notice"] = None
        return v

    def render_turn(self, result, text):
        if result["kind"] in ("dictionary", "find"):
            result["answer"] = result["message"]
            return
        super().render_turn(result, text)
        if (result.get("analysis") or {}).get("segmented"):
            result["answer"] += (
                "\n\nHe leído el mensaje por partes. Revisa las condiciones que dependan de otra frase."
            )
        notes = []
        for group in ("tasks", "habits", "pending"):
            for r in (result.get("analysis") or {}).get(group, []):
                if r.get("interpretation") and norm(r["interpretation"]) != norm(
                    r["title"]
                ):
                    notes.append(
                        "«" + r["title"] + "» como «" + r["interpretation"] + "»"
                    )
        if notes:
            result["answer"] += (
                "\n\nHe interpretado " + ", ".join(dict.fromkeys(notes[:3])) + "."
            )
        if (
            self.assistant_class is not Assistant42
            and not notes
            and result["kind"] in ("add", "no_tasks")
            and len(text.split()) <= 40
            and not re.search(
                r"\b(?:no|ni|tampoco|sin|si|nunca|dudo|igual|cuando|quiero saber)\b",
                norm(text),
            )
        ):
            m = re.fullmatch(
                r"(?:quiero|tengo que|me toca|debo|necesito) ((?:darle|dar|echarle|meterle|darles|pegarle|mojar|pegar|meter) .{3,78}?)(?: (?:hoy|mañana|a las|sobre las|el lunes)\b.*)?[.]?",
                text.strip(),
                re.I,
            )
            if m and (
                result["kind"] == "no_tasks" or norm(m[1]) in norm(result["answer"])
            ):
                suggestion = nearest(runtime.get().get("semantic"), m[1])
                if suggestion and norm(suggestion) not in norm(result["answer"]):
                    result["answer"] += (
                        f"\n\n¿Con «{m[1]}» quieres decir «{suggestion}»? Puedes indicarlo en Mis expresiones."
                    )
        result["answer"] = result["answer"].replace(
            "\n\nNo he guardado ni cambiado tareas reales.", ""
        )


class MobileService41(MobileService40):
    assistant_class = Assistant41

    def view(self, a, row, revision):
        v = super().view(a, row, revision)
        v["engine_version"] = 41
        return v

    def render_turn(self, result, text):
        super().render_turn(result, text)
        human_reply(result, text)


class MobileService42(MobileService41):
    assistant_class = Assistant42

    def view(self, a, row, revision):
        v = super().view(a, row, revision)
        # The model ABI and the independent language publication are distinct.
        v["language_version"] = language_pack.revision
        prompt = a.expression_prompt
        if prompt:
            v["expression_prompt"] = {
                "phase": prompt["phase"],
                "alias": prompt["alias"],
                "can_reuse": bool(prompt.get("original")),
                "meaning": prompt.get("meaning"),
            }
            v["awaiting_clarification"] = True
        return v

    def render_turn(self, result, text):
        if result["kind"] == "expression":
            result["answer"] = result["message"]
            return
        super().render_turn(result, text)
        summarize(result, text)

    def read_words(self, c, uid):
        row = c.execute(
            "SELECT entries FROM expressions WHERE uid=?", (uid,)
        ).fetchone()
        return json.loads(row[0]) if row else {}

    def words(self, uid, legacy=None):
        with self.connection() as c:
            if legacy is not None:
                c.execute(
                    "INSERT OR IGNORE INTO expressions VALUES (?,?)",
                    (uid, encode(normalized_map(legacy, strict=False))),
                )
            return self.read_words(c, uid)

    def store_words(self, c, uid, expected, updated):
        stored = self.read_words(c, uid)
        seen = checksum(encode(stored)) if isinstance(expected, str) else stored
        if seen != expected:
            raise IntegrationError(409, "expressions_changed")
        entries = normalized_map(updated, stored=stored)
        if entries is None:
            raise IntegrationError(422, "invalid_expression")
        payload = encode(entries)
        c.execute("INSERT OR REPLACE INTO expressions VALUES (?,?)", (uid, payload))
        return {"expressions": entries, "expressions_tag": checksum(payload)}

    def update_words(self, uid, expected, updated):
        with self.connection() as c:
            c.execute("BEGIN IMMEDIATE")
            return self.store_words(c, uid, expected, updated)

    def finish_turn(self, c, uid, response):
        cfg = runtime.get()
        if cfg.get("save_words"):
            self.store_words(c, uid, cfg["old_words"], cfg["aliases"])


@lru_cache(maxsize=1)
def _open(directory):
    svc = MobileService42(
        Path(directory) / "conversacion40.sqlite",
        lambda uid: (0, None),
        day=lambda: runtime.get()["day"],
    )
    with svc.connection() as c:
        c.execute(
            "CREATE TABLE IF NOT EXISTS expressions(uid TEXT PRIMARY KEY,entries TEXT NOT NULL)"
        )
        c.execute(
            "CREATE TABLE IF NOT EXISTS messages(uid TEXT NOT NULL,sid TEXT NOT NULL,revision INTEGER NOT NULL,user_text TEXT,reply TEXT,PRIMARY KEY(uid,sid,revision),FOREIGN KEY(uid,sid) REFERENCES sessions(uid,sid) ON DELETE CASCADE)"
        )
    return svc


def dispatch(raw, directory, semantic=None):
    req = json.loads(raw)
    op = req["op"]
    if op == "catalog":
        # These are built-in phrases only. Never return another profile's data.
        return encode({"groups": {**SECCIONES, "Giros y contexto": GIROS}})
    if op == "validate":
        return encode(
            {"valid": valid(canonical(req["alias"]), canonical(req["meaning"]))}
        )
    cfg = runtime.set(
        {
            "day": date.fromisoformat(req["day"]).isoformat(),
            "aliases": req.get("aliases", {}),
            "semantic": semantic,
        }
    )
    mode = rust45.classic.set(req.get("classic") is True)
    try:
        s = _open(directory)
        uid = ensure_uid(req["uid"])
        if op == "expressions":
            return encode(s.update_words(uid, req.get("before"), req.get("entries")))
        old = s.words(uid, req.get("legacy") if op in ("new", "get") else None)
        aliases = (
            normalized_map(req.get("aliases", {}), strict=False) if op == "turn" else {}
        )
        runtime.get().update(aliases={**aliases, **old}, old_words=old)
        sid = req.get("sid")
        if op == "new":
            v = s.create(uid)
            with s.connection() as c:
                c.execute(
                    "delete from sessions where uid=? and sid<>?",
                    (uid, v["session_id"]),
                )
        elif op == "get":
            v = s.get(uid, sid)
            with s.connection() as c:
                history = c.execute(
                    "select user_text,reply from messages where uid=? and sid=? order by revision desc limit 12",
                    (uid, sid),
                ).fetchall()
            v["history"] = [
                {"role": role, "text": msg}
                for turn in reversed(history)
                for role, msg in zip(("Tú", "LifeQuest AI"), turn)
            ]
        elif op == "delete":
            v = s.delete(uid, sid, req["revision"])
        elif op == "turn":
            v = s.turn(uid, sid, req["revision"], req["request_id"], req["text"])
            with s.connection() as c:
                c.execute(
                    "INSERT OR IGNORE INTO messages VALUES(?,?,?,?,?)",
                    (uid, sid, v["revision"], req["text"], v["result"]["answer"]),
                )
            v["result"] = {
                k: x
                for k, x in v["result"].items()
                if k in ("kind", "answer", "tasks_only", "can_apply")
            }
        else:
            raise IntegrationError(422, "invalid_operation")
        if op != "delete":
            # Flutter holds the previous mapping. Sync only when it changed.
            current = s.words(uid) if op == "turn" else old
            tag = checksum(encode(current))
            v["inference_backend"] = rust45.status()
            v["rust45_available"] = rust45.available()
            v["expressions_tag"] = tag
            if op != "turn" or req.get("expressions_tag") != tag:
                v["expressions"] = current
        return encode(v)
    except IntegrationError as e:
        return encode({"error": e.code, "status": e.status})
    except sqlite3.Error:
        return encode({"error": "local_storage", "status": 507})
    finally:
        rust45.classic.reset(mode)
        runtime.reset(cfg)
