"""Private FFI for the serial Android AI worker. No user text crosses this API.

The installed APK provides the *only* library used on Android. Downloads remain
data only. For desktop tests, use an absolute path in LIFEQUEST_RUST45_LIB.
"""
import os
import sys
from contextvars import ContextVar

import numpy as np

_ABI = 4501
_SIZE = 525365
_lib = None
_attempted = False
_ready = False
_reason = "not_loaded"
_calls = 0
classic = ContextVar("lifequest_classic", default=False)


def _disable(reason):
    global _lib, _ready, _reason, _attempted
    _attempted, _lib, _ready, _reason = True, None, False, reason


def configure(native_dir=None):
    """Call before loading models. Never look for native code in downloaded data."""
    global _attempted, _lib
    if _attempted:
        return
    _attempted = True
    if native_dir is not None:
        if not native_dir or not os.path.isabs(native_dir):
            return _disable("no_native_directory")
        path = os.path.join(native_dir, "liblifequest45.so")
    elif hasattr(sys, "getandroidapilevel") or sys.platform == "android":
        return _disable("no_android_library")
    else:
        path = os.getenv("LIFEQUEST_RUST45_LIB", "")
        if not os.path.isabs(path):
            return _disable("disabled")
    try:
        import ctypes as c
        lib = c.CDLL(path)
        lib.lq45_abi.argtypes = []
        lib.lq45_abi.restype = c.c_uint32
        if lib.lq45_abi() != _ABI:
            return _disable("abi")
        lib.lq45_infer.argtypes = [c.c_void_p, c.c_size_t] * 3
        lib.lq45_infer.restype = c.c_int32
        _lib = lib
    except (ImportError, OSError, AttributeError, ValueError, TypeError):
        _disable("unavailable")


def available():
    return _ready


def status():
    return "rust45" if _ready and not classic.get() else "numpy"


def diagnostics():
    # Tests only. No user text, tasks, personal aliases or input features.
    return status(), _reason, _calls


class Weights(dict):
    """Original NumPy keys as views of packed weights. No persistent second copy."""


def _layout():
    yield "word.weight", (4096, 64)
    yield "char.weight", (2048, 32)
    yield "proj.weight", (96, 96)
    yield "proj.bias", (96,)
    for i in range(4):
        yield f"convs.{i}.weight", (96, 96, 3)
        yield f"convs.{i}.bias", (96,)
        yield f"norms.{i}.weight", (96,)
        yield f"norms.{i}.bias", (96,)
    yield "attn.in_proj_weight", (288, 96)
    yield "attn.in_proj_bias", (288,)
    yield "attn.out_proj.weight", (96, 96)
    yield "attn.out_proj.bias", (96,)
    yield "norm.weight", (96,)
    yield "norm.bias", (96,)
    for name, a, b in (("ff.0",192,96), ("ff.2",96,192), ("out",19,96), ("boundary",2,96)):
        yield name + ".weight", (a, b)
        yield name + ".bias", (a,)


def _pack(model):
    m = Weights()
    m.packed = np.empty(_SIZE, dtype=np.float32)
    offset = 0
    for name, shape in _layout():
        w = model[name]
        if w.dtype != np.float32 or w.shape != shape:
            raise ValueError(name)
        if w.ndim == 3:
            w = w.transpose(0, 2, 1)
        dst = m.packed[offset:offset+w.size].reshape(w.shape)
        dst[:] = w
        m[name] = dst.transpose(0, 2, 1) if w.ndim == 3 else dst
        offset += w.size
    if offset != _SIZE or m.keys() != model.keys() or not np.isfinite(m.packed).all():
        raise ValueError("model")
    return m


def _invoke(model, x, heads):
    global _calls
    n = len(x)
    w = model.packed
    if (w.shape != (_SIZE,) or w.dtype != np.float32 or not w.flags.c_contiguous
            or not w.flags.aligned or x.shape != (n, 13) or x.dtype != np.int64
            or not x.flags.c_contiguous or not x.flags.aligned or not 1 <= n <= 2048):
        raise ValueError("layout")
    buf = np.zeros(n * (117 if heads else 96), np.float32)
    rc = _lib.lq45_infer(w.ctypes.data, w.size, x.ctypes.data, x.size, buf.ctypes.data, buf.size)
    if rc:
        raise ValueError("inference")
    _calls += 1
    hidden = buf[:n*96].reshape(n, 96)
    if not heads:
        return hidden
    return hidden, buf[n*96:n*115].reshape(n, 19), buf[n*115:].reshape(n, 2)


def prepare(model, reference):
    global _ready, _reason
    if "word.weight" not in model:
        return model
    configure()
    if _lib is None:
        return model
    try:
        packed = _pack(model)
        if not _ready:
            probe = np.arange(91, dtype=np.int64).reshape(7, 13) * 13
            actual = _invoke(packed, probe, True)
            expected = reference(model, probe)
            if not all(np.allclose(a, b, atol=1e-4, rtol=2e-4)
                       for a, b in zip(actual, expected)):
                raise ValueError("parity")
            _ready, _reason = True, "ok"
        return packed
    except (ValueError, KeyError, TypeError, ArithmeticError, MemoryError, OSError, AttributeError):
        _disable("model_or_probe")
        return model


def forward(model, x, heads):
    if not _ready or classic.get() or not isinstance(model, Weights) or not 1 <= len(x) <= 2048:
        return None
    try:
        return _invoke(model, x, heads)
    except (ValueError, TypeError, ArithmeticError, MemoryError, OSError, AttributeError):
        _disable("inference")
        return None
