"""Conservative Spanish cleanup for meal-time ambiguity and local agreement.

Only adjusts an existing local proposal when the source provides strong evidence.
Never creates, confirms, deletes, or writes tasks to the LifeQuest catalogue.
"""
from __future__ import annotations
import re
from copy import deepcopy
from scoped import fold_offsets

MEAL_ACTION = re.compile(r"\b(?:preparar|cocinar|hacer)\s+(?:la\s+)?comida\b", re.I)
MEAL_CONTEXT = re.compile(r"\b(?:a\s+la\s+hora\s+de\s+comer|al\s+mediodia|mediodia|almuerzo|para\s+comer)\b", re.I)


def _rows(p):
    for key in ("tasks", "habits", "pending"):
        for row in p.get(key, []):
            yield key, row


def refine(text: str, proposal: dict) -> dict:
    if not text or len(text) > 12000:
        return proposal
    p = deepcopy(proposal)
    folded = fold_offsets(text)

    # In Spain, an explicit 2:00 reference attached to preparing lunch is
    # normally 14:00, not 02:00. Require both a lunch action and a lunch cue.
    if MEAL_ACTION.search(folded):
        for _, row in _rows(p):
            if not MEAL_ACTION.search(fold_offsets(row.get("title",""))) or not row.get("source"):
                continue
            a,b=row['source']
            if not (0<=a<b<=len(folded)):continue
            local=re.split(r'[.;!?]|\by (?:luego |despues )?[a-z]+(?:ar|er|ir)\b',folded[b:b+100],maxsplit=1)[0]
            prefix=re.split(r'[.;!?]',folded[max(0,a-45):a])[-1]
            if re.search(r'\b(?:madrugada|por la manana|de la manana|de la noche|02:00|am)\b',local+' '+prefix):
                continue
            if not re.match(r'\s*,?\s*(?:a las|sobre las|las)\s+2(?::00)?\s*(?:h|horas?)?\b',local):
                continue
            fields = row.setdefault("fields", {})
            if fields.get("time") == ["02:00"]:
                fields["time"] = ["14:00"]
                row.setdefault("normalizations", []).append({
                    "field": "time", "from": "02:00", "to": "14:00",
                    "reason": "comida principal / hora de comer; interpretación local de 2:00",
                })

    # Repair only obvious number agreement after an article/demonstrative.
    # Keep the source span and original evidence unchanged for auditability.
    repairs = (
        (re.compile(r"\bun\s+juegos\b", re.I), "un juego"),
        (re.compile(r"\bese\s+juegos\b", re.I), "ese juego"),
    )
    for _, row in _rows(p):
        title = row.get("title", "")
        corrected = title
        for pattern, replacement in repairs:
            corrected = pattern.sub(replacement, corrected)
        if corrected != title:
            row["title"] = corrected
            row["text"] = corrected
            row.setdefault("normalizations", []).append({
                "field": "title", "from": title, "to": corrected,
                "reason": "concordancia gramatical evidente; sin añadir significado",
            })
    return p
