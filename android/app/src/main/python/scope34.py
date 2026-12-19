"""Conservative recovery of uncertain actions in natural Spanish.

V34 broadens cue coverage and preserves negative conditions, dates and explicit
alternatives. It only edits the local proposal object; it never writes to the app.
"""
from __future__ import annotations
import re
from copy import deepcopy
from scoped import fold_offsets
from discourse_dev import record, overlaps, infinitive, move, KEYS
from dialogue8 import schedule
from engine_v2 import temporal_fields
from candidates import INF

CUE = re.compile(
    r"(?<![\w])(?P<cue>"
    r"puede que\s+(?:tenga|tengamos) que|"
    r"(?:igual|quizas?|tal vez|a lo mejor)\s+(?:tengo|tenga|tendre|tendria) que|"
    r"no\s+(?:se|tengo claro)\s+si\s+(?:tengo que|debo|deberia)|"
    r"no estoy segur[oa]\s+de\s+si\s+(?:tengo que|debo|deberia)|"
    r"a ver si\s+(?:tengo que|debo)"
    r")\s+", re.I
)
CONDITION = re.compile(r"\s+(?P<condition>(?:si|cuando|en cuanto|siempre que|hasta que)\s+[^.!?;\n]{2,150})", re.I)
# A condition may contain "no" ("si no llega"), but not a contrast or a new
# independent activity. Activity-side negation remains forbidden.
BAD_CONDITION = re.compile(r"\b(?:pero|aunque|sino|o|y luego|despues|por otra parte|ademas)\b", re.I)
BAD_ACTIVITY = re.compile(r"\b(?:no|ni|tampoco|pero|aunque|sino|dijo|dice|segun|ella|ellos|ellas|usted|ustedes|nosotros|vosotros)\b", re.I)
REPORT_SPEECH = re.compile(r"\b(?:dijo|dice|comento|segun|cuenta|cree|piensa)\b[^.!?;\n]*$", re.I)
CONTRAST_CUT = re.compile(r"\s*,\s*(?:pero|aunque|sin embargo)\b", re.I)
NEXT_ACTION_CUT = re.compile(r"\s+(?:y luego|luego|despues|ademas|por otra parte)\s+(?=(?:tengo que|debo|necesito|quiero|me toca)\b)", re.I)
CONDITION_CUT = re.compile(r",\s*(?=(?:tengo que|debo|necesito|quiero|me toca)\b)", re.I)


def _rows(p):
    return [r for k in KEYS for r in p.get(k, [])]


def _is_infinitive_word(word):
    w = fold_offsets(word).strip().lower()
    if INF.fullmatch(w):
        return True
    for suffix in ("me", "te", "se", "lo", "la", "los", "las", "le", "les"):
        if w.endswith(suffix) and INF.fullmatch(w[:-len(suffix)]):
            return True
    return False


def _is_infinitive_phrase(value):
    first = value.split()[0] if value.split() else ""
    return infinitive(value) or _is_infinitive_word(first)


def _clean_span(text, a, b):
    while a < b and text[a] in " ,.;:!?\n":
        a += 1
    while b > a and text[b - 1] in " ,.;:!?\n":
        b -= 1
    return a, b


def _temporal_title(text, a, b):
    """Separate explicit date/time evidence from an action title."""
    raw = text[a:b]
    fields, clear, evidence, uncertain = schedule(raw)
    if clear or uncertain:
        return None
    cuts = []
    temporal = temporal_fields(raw)
    for e in temporal:
        if e.get("type", "").lower() in {"date", "time", "period", "days", "repeat", "duration"}:
            cuts.append(e["start"])
    # The base temporal recognizer does not yet label "esta tarde/noche/mañana".
    for m in re.finditer(r"\besta (?:manana|tarde|noche)\b", fold_offsets(raw)):
        if "period" in fields and fields["period"]:
            continue
        phrase = raw[m.start():m.end()]
        fields.setdefault("period", []).append(phrase)
        evidence.append({"field": "period", "text": phrase, "source": [m.start(), m.end()]})
        # "esta mañana" is a daypart, not the relative date "mañana".
        if fold_offsets(phrase) == "esta manana":
            fields.pop("date", None)
            evidence = [e for e in evidence if not (e.get("field") == "date" and m.start() <= e.get("source", [0, 0])[0] and e.get("source", [0, 0])[1] <= m.end())]
        cuts.append(m.start())
    title_end = a + min(cuts) if cuts else b
    ta, tb = _clean_span(text, a, title_end)
    title = text[ta:tb]
    # Do not keep dangling conjunctions or fillers at the end of the title.
    title = re.sub(r"\s+(?:y|o|tambien|también)$", "", title, flags=re.I).strip(" ,.;:!?")
    if not title:
        return None
    # Recompute the end after removing a trailing conjunction.
    tb = ta + len(title)
    if not _is_infinitive_phrase(title) or BAD_ACTIVITY.search(fold_offsets(title)):
        return None
    if len(title.split()) > 14:
        return None
    # The source string for each field must remain inside the action clause.
    # schedule() above gives relative evidence; convert only evidence that belongs
    # to the trimmed suffix, preserving all exact original spans.
    fixed_evidence = []
    for e in evidence:
        fixed_evidence.append({**e, "source": [a + e["source"][0], a + e["source"][1]]})
    return ta, tb, title, fields, fixed_evidence


def _existing_for_span(p, a, b):
    return [r for r in _rows(p) if overlaps(a, b, r)]


def _extend_truncated_row(text, row, a, b, title):
    """Extend a neural span only when it is a literal prefix at the same offset."""
    ra, rb = row.get("source", [None, None])
    if ra != a or rb is None or rb > b:
        return False
    old = fold_offsets(row.get("title", "")).strip()
    new = fold_offsets(title).strip()
    if not old or not new.startswith(old + " "):
        return False
    row.update(title=title, text=title, source=[a, b])
    return True


def _move_pending(p, row, state):
    if row not in p.get("pending", []):
        move(p, row, "pending", state)
    else:
        row["state"] = state


def _attach_condition(row, text, condition_span):
    if not condition_span:
        return True
    a, b = condition_span
    value = text[a:b].strip(" ,")
    current = row.get("condition")
    if current and current != value:
        return False
    row["condition"] = value
    row["condition_source"] = [a, b]
    row["state"] = "conditional"
    return True


def _attach_alternative(row, text, alt_span):
    if not alt_span:
        return True
    a, b = alt_span
    value = text[a:b].strip(" ,")
    if not value or not _is_infinitive_phrase(value) or BAD_ACTIVITY.search(fold_offsets(value)):
        return False
    current = row.get("alternatives", [])
    if current and all(fold_offsets(x.get("text", "")) != fold_offsets(value) for x in current):
        return False
    item = {"text": value, "source": [a, b]}
    if item not in current:
        row["alternatives"] = current + [item]
    return True


def _extract_one(text, n, p, cue_match):
    cue_end = cue_match.end()
    # Stay within the same sentence; a separate sentence is a separate proposal.
    sentence_end_match = re.search(r"[.!?;\n]", n[cue_end:])
    sentence_end = cue_end + sentence_end_match.start() if sentence_end_match else len(n)
    # A second uncertainty cue or an explicit new obligation starts a new event.
    next_cue = CUE.search(n, cue_end, sentence_end)
    if next_cue:
        sentence_end = min(sentence_end, next_cue.start())
    next_action = NEXT_ACTION_CUT.search(n, cue_end, sentence_end)
    if next_action:
        sentence_end = min(sentence_end, next_action.start())
    # Contrastive continuation usually describes a different thought. Do not absorb it.
    contrast = CONTRAST_CUT.search(n, cue_end, sentence_end)
    if contrast:
        sentence_end = min(sentence_end, contrast.start())
    body_start = cue_end
    body_end = sentence_end
    condition_match = CONDITION.search(n, body_start, body_end)
    condition_span = None
    if condition_match:
        c_start, c_end = condition_match.span("condition")
        c_cut = CONDITION_CUT.search(n, c_start, c_end)
        if c_cut:
            c_end = c_cut.start()
        body_end = condition_match.start()
        condition_span = (c_start, c_end)
        # Trim a trailing comma before the condition.
        while body_end > body_start and n[body_end - 1] in " ,":
            body_end -= 1
        # A condition with contrast or an alternative conjunction is not safely bounded.
        if BAD_CONDITION.search(n[condition_span[0]:condition_span[1]]):
            return
    raw_start, raw_end = _clean_span(text, body_start, body_end)
    if raw_start >= raw_end:
        return
    # A preceding reported-speech frame means the uncertainty belongs to somebody
    # else, not necessarily to the current user.
    prefix_start = max(n.rfind(".", 0, cue_match.start()), n.rfind("!", 0, cue_match.start()), n.rfind("?", 0, cue_match.start()), n.rfind(";", 0, cue_match.start()), n.rfind("\n", 0, cue_match.start())) + 1
    if REPORT_SPEECH.search(n[prefix_start:cue_match.start()]):
        return
    if text.lstrip().startswith("¿") or re.search(r'["«»“”]', text):
        return

    # Explicit alternatives in "no sé si debo X o Y" remain one pending decision.
    alt = re.fullmatch(r"\s*(?P<left>.+?)\s+o\s+(?P<right>.+?)\s*", n[raw_start:raw_end])
    if alt and cue_match.group("cue").startswith("no"):
        la, lb = raw_start + alt.start("left"), raw_start + alt.end("left")
        ra, rb = raw_start + alt.start("right"), raw_start + alt.end("right")
        left_info = _temporal_title(text, la, lb)
        right_info = _temporal_title(text, ra, rb)
        if not left_info or not right_info:
            return
        left_a, left_b, left_title, left_fields, left_ev = left_info
        right_a, right_b, right_title, right_fields, right_ev = right_info
        # Keep alternatives only when both sides are plain activities with no
        # competing schedule or conditions.
        if left_fields or right_fields:
            return
        spans = [(left_a, left_b, left_title), (right_a, right_b, right_title)]
        matched = []
        for a, b, t in spans:
            matched.extend(_existing_for_span(p, a, b))
        unique = list({id(r): r for r in matched}.values())
        if len(unique) > 1:
            # Two neural candidates can be collapsed only when they are exactly the
            # two alternatives from this one uncertainty clause.
            if any(not (r.get("source", [0, 0])[0] >= left_a and r.get("source", [0, 0])[1] <= right_b) for r in unique):
                return
            row = unique[0]
            for other in unique[1:]:
                if other in p.get("pending", []):
                    p["pending"].remove(other)
                for key in KEYS:
                    if other in p.get(key, []):
                        p[key].remove(other)
        elif unique:
            row = unique[0]
        else:
            row = record(text, left_a, left_b, "possible", source_rule="explicit_alternatives34")
            p.setdefault("pending", []).append(row)
        # Choose the alternative that matches the row's source/title as primary.
        rs = row.get("source", [left_a, left_b])
        primary = next((x for x in spans if x[0] == rs[0] or fold_offsets(row.get("title", "")) == fold_offsets(x[2])), spans[0])
        secondary = spans[1] if primary is spans[0] else spans[0]
        if primary[0] != rs[0] or primary[1] != rs[1]:
            if not _extend_truncated_row(text, row, primary[0], primary[1], primary[2]):
                if row.get("source") != [primary[0], primary[1]]:
                    return
        _move_pending(p, row, "possible")
        if not _attach_alternative(row, text, (secondary[0], secondary[1])):
            return
        row["uncertainty_source"] = [cue_match.start(), cue_match.end()]
        return

    action_norm = n[raw_start:raw_end]
    # Do not collapse two separate infinitive actions joined by "o" into one title.
    # Object alternatives ("llevar papeles o unos membrillos") remain one activity.
    for alt_match in re.finditer(r"\s+o\s+([a-z]+)\b", action_norm):
        if _is_infinitive_word(alt_match.group(1)):
            return
    info = _temporal_title(text, raw_start, raw_end)
    if not info:
        return
    a, b, title, fields, evidence = info
    # No activity may contain a negation, contrast, or second conjunction.
    if BAD_ACTIVITY.search(fold_offsets(title)):
        return
    matches = _existing_for_span(p, a, b)
    if len(matches) > 1:
        return
    if matches:
        row = matches[0]
        # A richer earlier repair may already have preserved a visit condition,
        # an object alternative, or an unresolved schedule. Do not flatten it.
        if row.get("condition") and not condition_span:
            return
        if row.get("alternative_object") or row.get("alternatives") or row.get("suggested_time") or row.get("schedule_unresolved"):
            return
        rs = row.get("source", [None, None])
        if rs[0] == a and rs[1] < b:
            if not _extend_truncated_row(text, row, a, b, title):
                return
        elif rs[0] == a and rs[1] > b:
            # Shorten a neural title only when the removed tail is exactly a
            # recognized temporal qualifier (e.g. "esta tarde").
            suffix = fold_offsets(text[b:rs[1]]).strip(" ,.;:!?")
            period_evidence = [e for e in evidence if e.get("field") == "period"]
            inside_period = any(e["source"][0] <= rs[1] <= e["source"][1] for e in period_evidence)
            inside_condition = bool(condition_span and b <= rs[1] <= condition_span[1])
            if suffix not in {"esta manana", "esta tarde", "esta noche", "esta"} and not inside_period and not inside_condition:
                return
            row.update(title=title, text=title, source=[a, b])
        elif rs != [a, b]:
            # A row fully contained in the exact action phrase is acceptable only
            # when its title already equals the source phrase (no fuzzy reassignment).
            if not (rs[0] == a and rs[1] == b and fold_offsets(row.get("title", "")) == fold_offsets(title)):
                return
        if row.get("alternatives"):
            return
        # Correct the common lexical ambiguity where "esta mañana" was partly
        # parsed as the relative date "mañana" by the earlier temporal recognizer.
        if any(fold_offsets(v) == "esta manana" for v in fields.get("period", [])):
            period_spans = [e["source"] for e in evidence if e.get("field") == "period"]
            for span in period_spans:
                row.setdefault("fields", {}).pop("date", None)
                row["evidence"] = [e for e in row.get("evidence", []) if not (e.get("field") == "date" and span[0] <= e.get("source", [0, 0])[0] and e.get("source", [0, 0])[1] <= span[1])]
        if fields:
            # Keep original explicit evidence. Add only fields missing from the neural
            # proposal, never overwrite a conflicting date/time already present.
            for key, values in fields.items():
                if key not in row.setdefault("fields", {}):
                    row["fields"][key] = values
                elif row["fields"][key] != values:
                    return
            row.setdefault("evidence", []).extend(e for e in evidence if e not in row.get("evidence", []))
        _move_pending(p, row, "conditional" if condition_span or row.get("condition") else "possible")
    else:
        # Do not create a second row over any other proposal's source span.
        if any(overlaps(a, b, r) for r in _rows(p)):
            return
        row = record(text, a, b, "conditional" if condition_span else "possible", fields, source_rule="explicit_uncertainty34")
        row["evidence"] = evidence
        p.setdefault("pending", []).append(row)
    if not _attach_condition(row, text, condition_span):
        return
    row["uncertainty_source"] = [cue_match.start(), cue_match.end()]


def _dedupe_alternative_rows(p):
    """Remove a duplicate pending row only when an alternative stores its exact span."""
    for key in KEYS:
        for row in list(p.get(key, [])):
            alternatives = row.get("alternatives", [])
            if not alternatives:
                continue
            for option in alternatives:
                span = option.get("source")
                value = fold_offsets(option.get("text", "")).strip()
                if not isinstance(span, list) or len(span) != 2 or not value:
                    continue
                for other_key in KEYS:
                    for other in list(p.get(other_key, [])):
                        if other is row or other.get("source") != span:
                            continue
                        if fold_offsets(other.get("title", "")).strip() == value:
                            p[other_key].remove(other)


def refine(text, proposal):
    if not text or len(text) > 12000:
        return proposal
    n = fold_offsets(text)
    p = deepcopy(proposal)
    stripped = text.strip()
    # A complete interrogative is a question, not an instruction to create a
    # tentative task. Remove only candidates sourced inside that single question.
    if stripped.startswith("¿") and stripped.endswith("?") and CUE.search(n):
        for key in KEYS:
            p[key] = [r for r in p.get(key, []) if not overlaps(0, len(text), r)]
        return p
    matches = list(CUE.finditer(n))
    for m in matches:
        _extract_one(text, n, p, m)
    _dedupe_alternative_rows(p)
    p.setdefault("pending", []).sort(key=lambda r: r.get("source", [0, 0])[0])
    return p
