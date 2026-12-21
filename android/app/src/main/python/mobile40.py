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
from integration14 import MobileService38, IntegrationError, encode
from planning40 import Assistant40, runtime
from assistant41 import Assistant41, human_reply
from language40 import nearest, valid_alias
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
            not notes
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


@lru_cache(maxsize=1)
def _open(directory):
    svc = MobileService41(
        Path(directory) / "conversacion40.sqlite",
        lambda uid: (0, None),
        day=lambda: runtime.get()["day"],
    )
    with svc.connection() as c:
        c.execute(
            "CREATE TABLE IF NOT EXISTS messages(uid TEXT NOT NULL,sid TEXT NOT NULL,revision INTEGER NOT NULL,user_text TEXT,reply TEXT,PRIMARY KEY(uid,sid,revision),FOREIGN KEY(uid,sid) REFERENCES sessions(uid,sid) ON DELETE CASCADE)"
        )
    return svc


def dispatch(raw, directory, semantic=None):
    req = json.loads(raw)
    op = req["op"]
    if op == "validate":
        return encode({"valid": valid_alias(req["alias"], req["meaning"])})
    cfg = runtime.set(
        {
            "day": date.fromisoformat(req["day"]).isoformat(),
            "aliases": req.get("aliases", {}),
            "semantic": semantic,
        }
    )
    try:
        s = _open(directory)
        uid = req["uid"]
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
        return encode(v)
    except IntegrationError as e:
        return encode({"error": e.code, "status": e.status})
    except sqlite3.Error:
        return encode({"error": "local_storage", "status": 507})
    finally:
        runtime.reset(cfg)
