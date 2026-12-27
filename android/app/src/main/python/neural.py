"""Portable inference for the three original LifeQuest token classifiers."""

from functools import lru_cache
from pathlib import Path
import numpy as np
from text_features import features, tokens
from decoder import decode
import rust45


@lru_cache(maxsize=8)
def load(path):
    with np.load(Path(path).with_suffix(".npz"), allow_pickle=False) as archive:
        return rust45.prepare(dict(archive), _reference)


def linear(m, x, n):
    return x @ m[n + ".weight"].T + m[n + ".bias"]


def soft(x, axis=-1):
    y = np.exp(x - x.max(axis, keepdims=True))
    return y / y.sum(axis, keepdims=True)


def gelu(x):
    # Vectorised normal CDF (Abramowitz and Stegun, 7.1.26).
    a = np.abs(x) * np.float32(0.70710678118)
    t = 1 / (1 + 0.3275911 * a)
    p = (
        ((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t
        + 0.254829592
    ) * t
    return 0.5 * x * (1 + np.sign(x) * (1 - p * np.exp(-a * a)))


def norm(m, x, k):
    x = x - x.mean(-1, keepdims=True)
    return (
        x / np.sqrt((x * x).mean(-1, keepdims=True) + 1e-5) * m[k + ".weight"]
        + m[k + ".bias"]
    )


def encode(t):
    return np.asarray([features(w) for w, _, _ in tokens(t)], np.int64).reshape(-1, 13)


def _numpy_context(m, x):
    if not len(x):
        return np.empty((0, len(m["proj.bias"])), np.float32)
    g = x[:, 1:]
    c = m["char.weight"][g].sum(1) / np.maximum(
        (g != 0).sum(1, keepdims=True), 1
    ).astype(np.float32)
    z = linear(m, np.concatenate([m["word.weight"][x[:, 0]], c], 1), "proj")
    for i, d in enumerate((1, 2, 4, 8)):
        p = np.pad(z, ((d, d), (0, 0)))
        v = np.concatenate([p[j : j + len(z)] for j in (0, d, d * 2)], axis=1)
        w = m[f"convs.{i}.weight"].transpose(0, 2, 1).reshape(len(z[0]), -1)
        z = norm(m, z + gelu(v @ w.T + m[f"convs.{i}.bias"]), f"norms.{i}")
    qkv = z @ m["attn.in_proj_weight"].T + m["attn.in_proj_bias"]
    q, k, v = qkv.reshape(len(z), 3, 4, -1).transpose(1, 2, 0, 3)
    a = soft((q @ k.transpose(0, 2, 1)) / np.float32(q.shape[-1] ** 0.5)) @ v
    z = norm(
        m, z + linear(m, a.transpose(1, 0, 2).reshape(z.shape), "attn.out_proj"), "norm"
    )
    return z + linear(m, gelu(linear(m, z, "ff.0")), "ff.2")


def _reference(m, x):
    z = _numpy_context(m, x)
    return z, soft(linear(m, z, "out")), soft(linear(m, z, "boundary"))


def context(m, t):
    x = encode(t)
    z = rust45.forward(m, x, False)
    return _numpy_context(m, x) if z is None else z


def predict_hidden(m, texts):
    out = []
    for t in texts:
        x = encode(t)
        z, p, b = rust45.forward(m, x, True) or _reference(m, x)
        out.append(
            (decode(t, p), [tok[1] for tok, v in zip(tokens(t), b) if v[1] > 0.6], z)
        )
    return out


def predict(m, texts):
    return [r[:2] for r in predict_hidden(m, texts)]
