from corpus import STATES
from text_features import tokens


def decode(text, p):
    out = []
    cur = None
    for (_, a, b), row in zip(tokens(text), p):
        lab = int(row.argmax())
        score = float(row[lab])
        if not lab:
            cur = None
            continue
        k = STATES[(lab - 1) // 2]
        first = lab % 2 == 1
        if first or cur is None or cur["state"] != k:
            cur = {"state": k, "start": a, "end": b, "text": text[a:b], "score": score}
            out.append(cur)
        else:
            cur["end"] = b
            cur["text"] = text[cur["start"] : b]
            cur["score"] = min(cur["score"], score)
    return out
