"""Built-in fighting SFX library and voice-effect presets for clip sounds."""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
LIB = HERE / "sound_library"
RATE = 22050

LIBRARY = [
    {"id": "hits_jab", "group": "Hits", "name": "Jab", "use": "Light punch / 5L"},
    {"id": "hits_hook", "group": "Hits", "name": "Hook", "use": "Heavier punch / 5H"},
    {"id": "hits_kick", "group": "Hits", "name": "Kick", "use": "Boot / 5K / sweep"},
    {"id": "hits_slap", "group": "Hits", "name": "Slap", "use": "Open-hand / parry sting"},
    {"id": "whoosh_swipe", "group": "Whoosh", "name": "Swipe", "use": "Arm travel before contact"},
    {"id": "whoosh_air", "group": "Whoosh", "name": "Air cut", "use": "Jump / dash / air attack"},
    {"id": "whoosh_cloth", "group": "Whoosh", "name": "Cloth", "use": "Cape / chain / coat flick"},
    {"id": "impact_thud", "group": "Impact", "name": "Thud", "use": "Body hit / knockdown"},
    {"id": "impact_slam", "group": "Impact", "name": "Slam", "use": "Grab release / crash"},
    {"id": "impact_crack", "group": "Impact", "name": "Crack", "use": "Counter / heavy confirm"},
    {"id": "block_guard", "group": "Block", "name": "Guard", "use": "Stand / crouch block"},
    {"id": "block_clang", "group": "Block", "name": "Clang", "use": "Weapon / metal parry"},
    {"id": "special_spark", "group": "Special", "name": "Spark", "use": "Charge tick / style flash"},
    {"id": "special_charge", "group": "Special", "name": "Charge", "use": "Meter charge / surge"},
    {"id": "special_boom", "group": "Special", "name": "Boom", "use": "Super / finisher hit"},
    {"id": "special_fire", "group": "Special", "name": "Fire burst", "use": "Flame / cough / yap"},
    {"id": "special_cough", "group": "Special", "name": "Cough puff", "use": "Sick Cough-style puff"},
    {"id": "voice_effort", "group": "Voice bed", "name": "Effort bed", "use": "Layer under a recorded grunt"},
]

VOICE_PRESETS = [
    {"id": "clean", "name": "Clean", "hint": "No extra color"},
    {"id": "radio", "name": "Radio", "hint": "Narrow band, slight grit"},
    {"id": "phone", "name": "Phone", "hint": "Tinny handset"},
    {"id": "megaphone", "name": "Megaphone", "hint": "Mid honk, clipped"},
    {"id": "monster", "name": "Monster", "hint": "Low and huge"},
    {"id": "chipmunk", "name": "Chipmunk", "hint": "High and tight"},
    {"id": "deep", "name": "Deep", "hint": "Dropped pitch, warm"},
    {"id": "robot", "name": "Robot", "hint": "Bitcrush + ring"},
    {"id": "arena", "name": "Arena", "hint": "Big hall"},
    {"id": "whisper", "name": "Whisper", "hint": "Breathy close-mic"},
]

PRESET_FX = {
    "clean": {},
    "radio": {"eq_low": -8, "eq_mid": 3, "eq_high": -4, "chorus": 8, "lim_on": 1, "lim_thresh": -6, "lim_ceil": -0.4, "lim_gain": 3},
    "phone": {"eq_low": -12, "eq_mid": 5, "eq_high": -8, "reverb": 8},
    "megaphone": {"eq_low": -4, "eq_mid": 8, "eq_high": -6, "volume": 2, "lim_on": 1, "lim_thresh": -8, "lim_ceil": -0.2, "lim_gain": 4},
    "monster": {"pitch": -7, "eq_low": 7, "eq_mid": -2, "eq_high": -5, "reverb": 22},
    "chipmunk": {"pitch": 7, "speed": 1.06, "eq_high": 4, "eq_low": -3},
    "deep": {"pitch": -5, "eq_low": 5, "eq_high": -3, "reverb": 12},
    "robot": {"eq_mid": 4, "chorus": 35, "echo": 12, "pitch": -1},
    "arena": {"reverb": 72, "echo": 28, "eq_low": 2, "eq_high": -2},
    "whisper": {"volume": -5, "eq_low": -10, "eq_high": 6, "reverb": 18},
}


def library_index() -> list[dict]:
    ensure_library()
    out = []
    for row in LIBRARY:
        p = LIB / f"{row['id']}.wav"
        item = dict(row)
        item["url"] = f"/library/{row['id']}.wav"
        item["has"] = p.is_file()
        out.append(item)
    return out


def library_path(sid: str) -> Path | None:
    safe = "".join(ch for ch in sid if ch.isalnum() or ch == "_")
    if not safe:
        return None
    ensure_library()
    p = (LIB / f"{safe}.wav").resolve()
    if LIB.resolve() not in p.parents and p.parent != LIB.resolve():
        return None
    return p if p.is_file() else None


def presets() -> list[dict]:
    return [dict(row) for row in VOICE_PRESETS]


def preset_fx(pid: str) -> dict:
    return dict(PRESET_FX.get(pid) or {})


def ensure_library() -> None:
    LIB.mkdir(parents=True, exist_ok=True)
    missing = [row for row in LIBRARY if not (LIB / f"{row['id']}.wav").is_file()]
    if not missing:
        return
    from audio import encode_wav

    makers = {
        "hits_jab": _jab,
        "hits_hook": _hook,
        "hits_kick": _kick,
        "hits_slap": _slap,
        "whoosh_swipe": _swipe,
        "whoosh_air": _air,
        "whoosh_cloth": _cloth,
        "impact_thud": _thud,
        "impact_slam": _slam,
        "impact_crack": _crack,
        "block_guard": _guard,
        "block_clang": _clang,
        "special_spark": _spark,
        "special_charge": _charge,
        "special_boom": _boom,
        "special_fire": _fire,
        "special_cough": _cough,
        "voice_effort": _effort,
    }
    for row in missing:
        fn = makers.get(row["id"])
        if fn is None:
            continue
        wav = encode_wav(fn(), RATE)
        (LIB / f"{row['id']}.wav").write_bytes(wav)


def _env(n: int, a: float, d: float, s: float = 0.0, r: float | None = None) -> np.ndarray:
    att = max(1, int(a * n))
    dec = max(1, int(d * n))
    rel = max(1, int((r if r is not None else 0.25) * n))
    e = np.zeros(n, dtype=np.float32)
    e[:att] = np.linspace(0, 1, att, endpoint=False)
    mid = min(n - rel, att + dec)
    if mid > att:
        e[att:mid] = np.linspace(1, s, mid - att, endpoint=False)
    if mid < n - rel:
        e[mid:n - rel] = s
    e[n - rel:] = np.linspace(e[n - rel - 1] if n - rel else s, 0, rel)
    return e


def _tone(n: int, freq: float, phase: float = 0.0) -> np.ndarray:
    t = np.arange(n, dtype=np.float32) / RATE
    return np.sin(2 * math.pi * freq * t + phase).astype(np.float32)


def _noise(n: int) -> np.ndarray:
    return (np.random.default_rng(7).uniform(-1, 1, n)).astype(np.float32)


def _low(x: np.ndarray, cut: float) -> np.ndarray:
    if x.size < 4:
        return x
    rc = 1.0 / (2 * math.pi * cut)
    dt = 1.0 / RATE
    a = dt / (rc + dt)
    y = np.empty_like(x)
    acc = 0.0
    for i, s in enumerate(x):
        acc += a * (s - acc)
        y[i] = acc
    return y


def _high(x: np.ndarray, cut: float) -> np.ndarray:
    return x - _low(x, cut)


def _norm(x: np.ndarray, peak: float = 0.86) -> np.ndarray:
    m = float(np.max(np.abs(x))) if x.size else 0.0
    if m < 1e-8:
        return x.astype(np.float32)
    return (x * (peak / m)).astype(np.float32)


def _jab() -> np.ndarray:
    n = int(0.14 * RATE)
    click = _high(_noise(n), 1800) * _env(n, 0.02, 0.18, 0.0, 0.4)
    body = _tone(n, 140) * _env(n, 0.01, 0.22, 0.0, 0.5)
    return _norm(click * 0.55 + body * 0.7)


def _hook() -> np.ndarray:
    n = int(0.22 * RATE)
    body = _tone(n, 90) * _env(n, 0.03, 0.3, 0.05, 0.4)
    mid = _tone(n, 220) * _env(n, 0.02, 0.2, 0.0, 0.45)
    air = _low(_noise(n), 900) * _env(n, 0.04, 0.35, 0.0, 0.4)
    return _norm(body * 0.8 + mid * 0.35 + air * 0.4)


def _kick() -> np.ndarray:
    n = int(0.2 * RATE)
    t = np.arange(n, dtype=np.float32) / RATE
    sweep = np.sin(2 * math.pi * (180 * np.exp(-t * 28) + 50) * t)
    thump = _low(_noise(n), 220) * _env(n, 0.01, 0.25, 0.0, 0.5)
    return _norm(sweep * _env(n, 0.01, 0.28, 0.0, 0.45) * 0.85 + thump * 0.45)


def _slap() -> np.ndarray:
    n = int(0.11 * RATE)
    snap = _high(_noise(n), 2400) * _env(n, 0.01, 0.12, 0.0, 0.5)
    pop = _tone(n, 520) * _env(n, 0.01, 0.08, 0.0, 0.6)
    return _norm(snap * 0.8 + pop * 0.35)


def _swipe() -> np.ndarray:
    n = int(0.28 * RATE)
    t = np.arange(n, dtype=np.float32) / RATE
    band = _high(_low(_noise(n), 2800), 400)
    sweep = band * (0.35 + 0.65 * np.sin(math.pi * np.clip(t / 0.28, 0, 1)))
    return _norm(sweep * _env(n, 0.12, 0.35, 0.15, 0.35))


def _air() -> np.ndarray:
    n = int(0.24 * RATE)
    return _norm(_high(_noise(n), 900) * _env(n, 0.08, 0.4, 0.1, 0.4))


def _cloth() -> np.ndarray:
    n = int(0.2 * RATE)
    rustle = _high(_low(_noise(n), 3500), 700)
    return _norm(rustle * _env(n, 0.05, 0.3, 0.08, 0.45) * 0.7)


def _thud() -> np.ndarray:
    n = int(0.32 * RATE)
    boom = _tone(n, 62) * _env(n, 0.02, 0.35, 0.08, 0.45)
    dirt = _low(_noise(n), 180) * _env(n, 0.02, 0.4, 0.05, 0.4)
    return _norm(boom * 0.9 + dirt * 0.5)


def _slam() -> np.ndarray:
    n = int(0.38 * RATE)
    boom = _tone(n, 48) * _env(n, 0.015, 0.28, 0.1, 0.5)
    slap = _high(_noise(n), 1200) * _env(n, 0.01, 0.08, 0.0, 0.7)
    return _norm(boom * 0.85 + slap * 0.4)


def _crack() -> np.ndarray:
    n = int(0.16 * RATE)
    tick = _high(_noise(n), 3200) * _env(n, 0.005, 0.06, 0.0, 0.7)
    wood = _tone(n, 310) * _env(n, 0.01, 0.12, 0.0, 0.55)
    return _norm(tick * 0.75 + wood * 0.45)


def _guard() -> np.ndarray:
    n = int(0.18 * RATE)
    pad = _low(_noise(n), 600) * _env(n, 0.02, 0.2, 0.05, 0.5)
    tick = _tone(n, 880) * _env(n, 0.01, 0.08, 0.0, 0.6)
    return _norm(pad * 0.7 + tick * 0.35)


def _clang() -> np.ndarray:
    n = int(0.26 * RATE)
    a = _tone(n, 1480) * _env(n, 0.01, 0.15, 0.08, 0.6)
    b = _tone(n, 2210, 0.4) * _env(n, 0.01, 0.2, 0.05, 0.55)
    return _norm(a * 0.55 + b * 0.45)


def _spark() -> np.ndarray:
    n = int(0.2 * RATE)
    zaps = np.zeros(n, dtype=np.float32)
    rng = np.random.default_rng(3)
    for _ in range(6):
        i = int(rng.integers(0, n - 80))
        burst = _high(_noise(90), 4000) * _env(90, 0.05, 0.2, 0.0, 0.5)
        zaps[i:i + 90] += burst[: min(90, n - i)]
    return _norm(zaps)


def _charge() -> np.ndarray:
    n = int(0.55 * RATE)
    t = np.arange(n, dtype=np.float32) / RATE
    hum = np.sin(2 * math.pi * (90 + 40 * t) * t)
    hiss = _high(_noise(n), 2500) * (0.15 + 0.55 * t / 0.55)
    return _norm(hum * _env(n, 0.15, 0.2, 0.7, 0.2) * 0.55 + hiss * 0.35)


def _boom() -> np.ndarray:
    n = int(0.5 * RATE)
    t = np.arange(n, dtype=np.float32) / RATE
    boom = np.sin(2 * math.pi * (70 * np.exp(-t * 6) + 36) * t)
    air = _low(_noise(n), 500) * _env(n, 0.02, 0.35, 0.1, 0.4)
    return _norm(boom * _env(n, 0.01, 0.3, 0.12, 0.45) + air * 0.4)


def _fire() -> np.ndarray:
    n = int(0.42 * RATE)
    roar = _low(_high(_noise(n), 180), 1400)
    flicker = (0.65 + 0.35 * np.sin(2 * math.pi * 18 * np.arange(n) / RATE))
    return _norm(roar * flicker * _env(n, 0.08, 0.25, 0.45, 0.3))


def _cough() -> np.ndarray:
    n = int(0.28 * RATE)
    puff = _low(_noise(n), 900) * _env(n, 0.04, 0.18, 0.05, 0.5)
    tick = _tone(n, 190) * _env(n, 0.03, 0.12, 0.0, 0.55)
    return _norm(puff * 0.8 + tick * 0.25)


def _effort() -> np.ndarray:
    n = int(0.22 * RATE)
    chest = _tone(n, 130) * _env(n, 0.08, 0.25, 0.2, 0.4)
    air = _high(_noise(n), 700) * _env(n, 0.1, 0.3, 0.1, 0.4)
    return _norm(chest * 0.55 + air * 0.28, 0.55)
