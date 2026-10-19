"""Per-clip animation sound for Sprite Studio.

Source WAV lives in the fighter draft. Mix FX are baked to mix.wav so the
game can play a finished file. Preview in the browser can still tweak live.
"""
from __future__ import annotations

import io
import json
import math
import shutil
import wave
from pathlib import Path

import numpy as np

from catalog import ASSETS, GAME, WORK, fighter_json_path, load_fighter_raw, save_json, touch_live

RATE = 22050
VOICE = GAME / "assets" / "voice"

DEFAULT_FX = {
    "volume": 0.0,
    "eq_low": 0.0,
    "eq_mid": 0.0,
    "eq_high": 0.0,
    "reverb": 0.0,
    "echo": 0.0,
    "chorus": 0.0,
    "limiter": 0.0,
}

HINT_BY_CLIP = {
    "light_quick": "effort0", "light_b": "effort0", "light_c": "hit0",
    "elbow": "hit1", "heavy_b": "heavy0", "heavy_normal": "heavy0",
    "crouch_light": "effort0", "low_sweep": "heavy0", "crouch_heavy": "heavy0",
    "air_l": "effort0", "air_m": "hit1", "air_h": "heavy0", "air_k": "hit1",
    "hit_light": "hit0", "hit_heavy": "heavy0", "ko": "ko0", "ko_loop": "ko0",
    "stand_block": "effort0", "crouch_block": "effort0",
    "dash": "effort0", "jump": "effort0", "charge": "heavy0",
    "intro": "taunt0",
    "counter_parry": "hit1", "chase": "call0", "crash": "heavy0",
    "exchange": "call0", "reflect": "hit1", "surge": "call1",
}


def draft_sound_dir(fid: str, clip: str) -> Path:
    return WORK / fid / "sound" / clip


def game_sound_file(fid: str, clip: str) -> Path:
    return ASSETS / fid / "sound" / f"{clip}.wav"


def game_sound_res(fid: str, clip: str) -> str:
    return f"res://assets/fighters/{fid}/sound/{clip}.wav"


def _fx_path(fid: str, clip: str) -> Path:
    return draft_sound_dir(fid, clip) / "fx.json"


def _source_path(fid: str, clip: str) -> Path:
    return draft_sound_dir(fid, clip) / "source.wav"


def _mix_path(fid: str, clip: str) -> Path:
    return draft_sound_dir(fid, clip) / "mix.wav"


def default_fx() -> dict:
    return dict(DEFAULT_FX)


def load_fx(fid: str, clip: str) -> dict:
    p = _fx_path(fid, clip)
    fx = default_fx()
    if p.is_file():
        try:
            data = json.loads(p.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                fx.update({k: float(data.get(k, fx[k])) for k in fx})
        except (OSError, ValueError, TypeError):
            pass
    return fx


def save_fx(fid: str, clip: str, fx: dict) -> dict:
    out = default_fx()
    for k in out:
        if k in fx:
            out[k] = float(fx[k])
    dest = draft_sound_dir(fid, clip)
    dest.mkdir(parents=True, exist_ok=True)
    _fx_path(fid, clip).write_text(json.dumps(out, indent=2), encoding="utf-8")
    return out


def has_source(fid: str, clip: str) -> bool:
    return _source_path(fid, clip).is_file()


def hint_wav(fid: str, clip: str, slot: dict | None = None) -> Path | None:
    hint = hint_for(fid, clip, slot)
    if not hint:
        return None
    p = voice_dir(fid) / f"{hint['key']}.wav"
    return p if p.is_file() else None


def voice_wav(fid: str, key: str) -> Path | None:
    if not key:
        return None
    p = voice_dir(fid) / f"{Path(key).stem}.wav"
    return p if p.is_file() else None


def load_clip_samples(fid: str, clip: str, slot: dict | None = None, key: str = "") -> tuple[np.ndarray, int]:
    src = _source_path(fid, clip)
    if src.is_file():
        return read_wav(src)
    p = hint_wav(fid, clip, slot) or voice_wav(fid, key)
    if p is not None:
        return read_wav(p)
    raise ValueError("No sound on this clip yet. Upload one or pick a fighter voice.")


def ensure_source(fid: str, clip: str, slot: dict | None = None, key: str = "") -> None:
    if has_source(fid, clip):
        return
    p = hint_wav(fid, clip, slot) or voice_wav(fid, key)
    if p is None:
        raise ValueError("No sound on this clip yet. Upload one or pick a fighter voice.")
    dest = draft_sound_dir(fid, clip)
    dest.mkdir(parents=True, exist_ok=True)
    samples, sr = read_wav(p)
    _source_path(fid, clip).write_bytes(encode_wav(samples, sr))
    (dest / "meta.json").write_text(json.dumps({"name": p.name}), encoding="utf-8")
    if not _fx_path(fid, clip).is_file():
        save_fx(fid, clip, default_fx())


def voice_dir(fid: str) -> Path:
    return VOICE / fid


def list_voice(fid: str) -> list[dict]:
    folder = voice_dir(fid)
    if not folder.is_dir():
        return []
    out = []
    for p in sorted(folder.glob("*.wav")):
        out.append({
            "key": p.stem,
            "name": p.name,
            "url": f"/voice/{fid}/{p.name}",
        })
    return out


def hint_for(fid: str, clip: str, slot: dict | None = None) -> dict | None:
    key = HINT_BY_CLIP.get(clip)
    if not key:
        cls = str((slot or {}).get("class") or "")
        kind = str((slot or {}).get("move_kind") or "")
        if cls == "quick":
            key = "effort0"
        elif cls in ("long", "super"):
            key = "heavy0" if kind != "parry" else "hit1"
        elif str((slot or {}).get("tier") or "") in ("super", "finisher", "style"):
            key = "call0"
    if not key:
        return None
    p = voice_dir(fid) / f"{key}.wav"
    if not p.is_file():
        return None
    return {
        "key": key,
        "name": p.name,
        "url": f"/voice/{fid}/{p.name}",
        "reason": "Fighter voice already on this kit — hear it, then replace or keep.",
    }


def clip_sound_info(fid: str, clip: str, slot: dict | None = None) -> dict:
    src = _source_path(fid, clip)
    mix = _mix_path(fid, clip)
    fx = load_fx(fid, clip)
    stamp = 0
    play = mix if mix.is_file() else src
    if play.is_file():
        stamp = int(play.stat().st_mtime_ns)
    name = ""
    meta = draft_sound_dir(fid, clip) / "meta.json"
    if meta.is_file():
        try:
            name = str(json.loads(meta.read_text(encoding="utf-8")).get("name") or "")
        except (OSError, ValueError):
            name = ""
    if not name and src.is_file():
        name = "source.wav"
    raw = load_fighter_raw(fid) or {}
    live = ""
    clip_raw = ((raw.get("clips") or {}).get(clip) or {})
    live = str(clip_raw.get("sound") or "")
    return {
        "has": src.is_file() or bool(live),
        "name": name,
        "fx": fx,
        "source_url": f"/sound/{fid}/{clip}/source.wav?v={stamp}" if src.is_file() else "",
        "mix_url": f"/sound/{fid}/{clip}/mix.wav?v={stamp}" if (mix.is_file() or src.is_file()) else "",
        "live": live,
        "voice": list_voice(fid),
        "hint": hint_for(fid, clip, slot),
    }


def resolve_sound_file(fid: str, clip: str, which: str) -> Path | None:
    if which == "source":
        p = _source_path(fid, clip)
        return p if p.is_file() else None
    mix = _mix_path(fid, clip)
    if mix.is_file():
        return mix
    src = _source_path(fid, clip)
    return src if src.is_file() else None


def resolve_voice_file(fid: str, name: str) -> Path | None:
    p = (voice_dir(fid) / Path(name).name).resolve()
    folder = voice_dir(fid).resolve()
    if folder not in p.parents and p.parent != folder:
        return None
    return p if p.is_file() else None


def write_source(fid: str, clip: str, data: bytes, name: str = "") -> dict:
    samples, sr = decode_audio(data)
    if samples is None or samples.size == 0:
        raise ValueError("Could not read that audio file. Use WAV, or a file the browser can decode.")
    dest = draft_sound_dir(fid, clip)
    dest.mkdir(parents=True, exist_ok=True)
    wav = encode_wav(samples, sr)
    _source_path(fid, clip).write_bytes(wav)
    (dest / "meta.json").write_text(json.dumps({"name": name or "source.wav"}), encoding="utf-8")
    save_fx(fid, clip, load_fx(fid, clip))
    bake_mix(fid, clip)
    publish_sound(fid, clip)
    return clip_sound_info(fid, clip)


def assign_voice(fid: str, clip: str, key: str) -> dict:
    src = voice_dir(fid) / f"{Path(key).stem}.wav"
    if not src.is_file():
        raise ValueError(f"No voice file {key}.wav for this fighter.")
    return write_source(fid, clip, src.read_bytes(), src.name)


def clear_sound(fid: str, clip: str) -> dict:
    dest = draft_sound_dir(fid, clip)
    if dest.is_dir():
        for p in dest.glob("*"):
            if p.is_file():
                p.unlink()
    game = game_sound_file(fid, clip)
    if game.is_file():
        game.unlink()
    raw = load_fighter_raw(fid) or {}
    if clip in (raw.get("clips") or {}):
        raw["clips"][clip].pop("sound", None)
        save_json(fighter_json_path(fid), raw)
        touch_live([fid])
    return clip_sound_info(fid, clip)


def set_mix(fid: str, clip: str, fx: dict, slot: dict | None = None, key: str = "") -> dict:
    ensure_source(fid, clip, slot, key)
    save_fx(fid, clip, fx)
    bake_mix(fid, clip)
    publish_sound(fid, clip)
    return clip_sound_info(fid, clip, slot)


def bake_mix(fid: str, clip: str) -> Path | None:
    src = _source_path(fid, clip)
    if not src.is_file():
        return None
    samples, sr = read_wav(src)
    mixed = apply_fx(samples, sr, load_fx(fid, clip))
    wav = encode_wav(mixed, sr)
    dest = _mix_path(fid, clip)
    dest.write_bytes(wav)
    return dest


def publish_sound(fid: str, clip: str) -> None:
    raw = load_fighter_raw(fid)
    if not raw:
        return
    push_sound(fid, clip, raw)
    save_json(fighter_json_path(fid), raw)
    touch_live([fid])


def push_sound(fid: str, clip: str, raw: dict) -> None:
    mix = resolve_sound_file(fid, clip, "mix")
    if mix is None or not mix.is_file():
        if raw and clip in (raw.get("clips") or {}):
            raw["clips"][clip].pop("sound", None)
        return
    dest = game_sound_file(fid, clip)
    dest.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(mix, dest)
    if raw is not None and clip in (raw.get("clips") or {}):
        raw["clips"][clip]["sound"] = game_sound_res(fid, clip)


def preview_wav(fid: str, clip: str, fx: dict | None = None, slot: dict | None = None, key: str = "") -> bytes:
    samples, sr = load_clip_samples(fid, clip, slot, key)
    mixed = apply_fx(samples, sr, fx or load_fx(fid, clip))
    return encode_wav(mixed, sr)


# ---- wav / dsp ----------------------------------------------------------------

def decode_audio(data: bytes) -> tuple[np.ndarray | None, int]:
    if len(data) >= 12 and data[:4] == b"RIFF" and data[8:12] == b"WAVE":
        try:
            return read_wav_bytes(data)
        except Exception:
            return None, RATE
    return None, RATE


def read_wav(path: Path) -> tuple[np.ndarray, int]:
    return read_wav_bytes(path.read_bytes())


def read_wav_bytes(data: bytes) -> tuple[np.ndarray, int]:
    with wave.open(io.BytesIO(data), "rb") as w:
        ch = w.getnchannels()
        sw = w.getsampwidth()
        sr = w.getframerate() or RATE
        n = w.getnframes()
        raw = w.readframes(n)
    if sw == 1:
        x = np.frombuffer(raw, dtype=np.uint8).astype(np.float32)
        x = (x - 128.0) / 128.0
    elif sw == 2:
        x = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
    elif sw == 3:
        b = np.frombuffer(raw, dtype=np.uint8)
        if b.size % 3:
            b = b[: b.size - (b.size % 3)]
        packed = b.reshape(-1, 3)
        val = packed[:, 0].astype(np.int32) | (packed[:, 1].astype(np.int32) << 8) | (packed[:, 2].astype(np.int32) << 16)
        val = np.where(val & 0x800000, val - 0x1000000, val)
        x = val.astype(np.float32) / 8388608.0
    else:
        x = np.frombuffer(raw, dtype=np.int32).astype(np.float32) / 2147483648.0
    if ch > 1:
        x = x.reshape(-1, ch).mean(axis=1)
    if sr != RATE and sr > 0 and x.size:
        dur = x.size / float(sr)
        n = max(1, int(dur * RATE))
        t_old = np.linspace(0.0, 1.0, x.size, endpoint=False)
        t_new = np.linspace(0.0, 1.0, n, endpoint=False)
        x = np.interp(t_new, t_old, x).astype(np.float32)
        sr = RATE
    return x.astype(np.float32), int(sr or RATE)


def encode_wav(samples: np.ndarray, sr: int = RATE) -> bytes:
    x = np.clip(samples.astype(np.float32), -1.0, 1.0)
    pcm = (x * 32767.0).astype(np.int16)
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(int(sr or RATE))
        w.writeframes(pcm.tobytes())
    return buf.getvalue()


def _biquad(x: np.ndarray, b0, b1, b2, a1, a2) -> np.ndarray:
    y = np.zeros_like(x, dtype=np.float32)
    x1 = x2 = y1 = y2 = 0.0
    for i, s in enumerate(x):
        o = b0 * s + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1 = x1, s
        y2, y1 = y1, o
        y[i] = o
    return y


def _shelf_or_peak(x: np.ndarray, sr: int, freq: float, gain_db: float, kind: str) -> np.ndarray:
    if abs(gain_db) < 0.05:
        return x
    a = 10.0 ** (gain_db / 40.0)
    w0 = 2.0 * math.pi * freq / float(sr)
    cosw = math.cos(w0)
    sinw = math.sin(w0)
    q = 0.7
    alpha = sinw / (2.0 * q)
    if kind == "low":
        b0 = a * ((a + 1) - (a - 1) * cosw + 2 * math.sqrt(a) * alpha)
        b1 = 2 * a * ((a - 1) - (a + 1) * cosw)
        b2 = a * ((a + 1) - (a - 1) * cosw - 2 * math.sqrt(a) * alpha)
        a0 = (a + 1) + (a - 1) * cosw + 2 * math.sqrt(a) * alpha
        a1 = -2 * ((a - 1) + (a + 1) * cosw)
        a2 = (a + 1) + (a - 1) * cosw - 2 * math.sqrt(a) * alpha
    elif kind == "high":
        b0 = a * ((a + 1) + (a - 1) * cosw + 2 * math.sqrt(a) * alpha)
        b1 = -2 * a * ((a - 1) + (a + 1) * cosw)
        b2 = a * ((a + 1) + (a - 1) * cosw - 2 * math.sqrt(a) * alpha)
        a0 = (a + 1) - (a - 1) * cosw + 2 * math.sqrt(a) * alpha
        a1 = 2 * ((a - 1) - (a + 1) * cosw)
        a2 = (a + 1) - (a - 1) * cosw - 2 * math.sqrt(a) * alpha
    else:
        b0 = 1 + alpha * a
        b1 = -2 * cosw
        b2 = 1 - alpha * a
        a0 = 1 + alpha / a
        a1 = -2 * cosw
        a2 = 1 - alpha / a
    return _biquad(x, b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0)


def _delay_mix(x: np.ndarray, delay: int, fb: float, mix: float) -> np.ndarray:
    if delay < 1 or mix <= 0.001:
        return x
    y = x.copy()
    for i in range(delay, y.size):
        y[i] += y[i - delay] * fb
    return (x * (1.0 - mix) + y * mix).astype(np.float32)


def apply_fx(samples: np.ndarray, sr: int, fx: dict) -> np.ndarray:
    x = samples.astype(np.float32)
    vol = float(fx.get("volume", 0.0))
    x *= 10.0 ** (vol / 20.0)
    x = _shelf_or_peak(x, sr, 180.0, float(fx.get("eq_low", 0.0)), "low")
    x = _shelf_or_peak(x, sr, 1200.0, float(fx.get("eq_mid", 0.0)), "peak")
    x = _shelf_or_peak(x, sr, 6500.0, float(fx.get("eq_high", 0.0)), "high")
    echo = max(0.0, min(100.0, float(fx.get("echo", 0.0)))) / 100.0
    if echo > 0.01:
        x = _delay_mix(x, int(0.18 * sr), 0.32 * echo, 0.42 * echo)
    reverb = max(0.0, min(100.0, float(fx.get("reverb", 0.0)))) / 100.0
    if reverb > 0.01:
        wet = x * 0.0
        for d, fb in ((0.029, 0.72), (0.037, 0.68), (0.041, 0.64), (0.053, 0.60)):
            wet = wet + _delay_mix(x, max(1, int(d * sr)), fb * reverb, 1.0)
        wet *= 0.25
        x = x * (1.0 - 0.55 * reverb) + wet * (0.55 * reverb)
    chorus = max(0.0, min(100.0, float(fx.get("chorus", 0.0)))) / 100.0
    if chorus > 0.01:
        depth = max(1, int(0.004 * chorus * sr))
        base = max(1, int(0.012 * sr))
        lfo = (np.sin(2.0 * math.pi * 1.15 * np.arange(x.size) / sr) * 0.5 + 0.5)
        idx = np.arange(x.size) - base - lfo * depth
        idx = np.clip(idx, 0, x.size - 1)
        i0 = idx.astype(np.int32)
        frac = idx - i0
        i1 = np.clip(i0 + 1, 0, x.size - 1)
        ch = x[i0] * (1.0 - frac) + x[i1] * frac
        x = x * (1.0 - 0.45 * chorus) + ch * (0.45 * chorus)
    lim = max(0.0, min(100.0, float(fx.get("limiter", 0.0)))) / 100.0
    if lim > 0.01:
        thresh = 1.0 - 0.72 * lim
        peak = float(np.max(np.abs(x))) if x.size else 1.0
        if peak > thresh and peak > 1e-6:
            x = x * (thresh / peak)
        makeup = 1.0 + 0.35 * lim
        x = np.clip(x * makeup, -0.98, 0.98)
    else:
        x = np.clip(x, -1.0, 1.0)
    return x.astype(np.float32)
