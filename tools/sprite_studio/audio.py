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

from catalog import ASSETS, GAME, WORK, assets_root, fighter_json_path, is_forge, load_fighter_raw, save_json, touch_live
from sound_lib import library_index, library_path, preset_fx, presets

RATE = 22050
VOICE = GAME / "assets" / "voice"
LAYER_KINDS = ("record", "import", "library")

DEFAULT_FX = {
    "volume": 0.0,
    "eq_low": 0.0,
    "eq_mid": 0.0,
    "eq_high": 0.0,
    "reverb": 0.0,
    "echo": 0.0,
    "chorus": 0.0,
    "limiter": 0.0,
    "lim_on": 0.0,
    "lim_thresh": 0.0,
    "lim_ceil": -0.3,
    "lim_rel": 80.0,
    "lim_gain": 0.0,
    "pitch": 0.0,
    "speed": 1.0,
    "voice": 0.0,
}

LAYER_DEFAULTS = {
    "record": {"id": "record", "kind": "record", "name": "", "gain": 0.0, "mute": 0.0, "library_id": ""},
    "import": {"id": "import", "kind": "import", "name": "", "gain": 0.0, "mute": 0.0, "library_id": ""},
    "library": {"id": "library", "kind": "library", "name": "", "gain": -2.0, "mute": 0.0, "library_id": ""},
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
    "select": "taunt0",
    "counter_parry": "hit1", "air_parry": "hit1", "parry_stun": "hit0",
    "uppercut": "heavy0", "throw": "heavy0", "grabbed": "hit1", "thrown": "hit0",
    "chase": "call0", "crash": "heavy0",
    "exchange": "call0", "reflect": "hit1", "surge": "call1",
}


def draft_sound_dir(fid: str, clip: str) -> Path:
    return WORK / fid / "sound" / clip


def game_sound_file(fid: str, clip: str) -> Path:
    return assets_root(fid) / "sound" / f"{clip}.wav"


def game_sound_res(fid: str, clip: str) -> str:
    if is_forge(fid):
        return f"user://forge/fighters/{fid}/v1/sound/{clip}.wav"
    return f"res://assets/fighters/{fid}/sound/{clip}.wav"


def _fx_path(fid: str, clip: str) -> Path:
    return draft_sound_dir(fid, clip) / "fx.json"


def _source_path(fid: str, clip: str) -> Path:
    return draft_sound_dir(fid, clip) / "source.wav"


def _mix_path(fid: str, clip: str) -> Path:
    return draft_sound_dir(fid, clip) / "mix.wav"


def _layers_path(fid: str, clip: str) -> Path:
    return draft_sound_dir(fid, clip) / "layers.json"


def _layer_wav(fid: str, clip: str, kind: str) -> Path:
    return draft_sound_dir(fid, clip) / f"{kind}.wav"


def _meta_path(fid: str, clip: str) -> Path:
    return draft_sound_dir(fid, clip) / "meta.json"


def default_fx() -> dict:
    return dict(DEFAULT_FX)


def load_fx(fid: str, clip: str) -> dict:
    p = _fx_path(fid, clip)
    fx = default_fx()
    data = {}
    if p.is_file():
        try:
            raw = json.loads(p.read_text(encoding="utf-8"))
            if isinstance(raw, dict):
                data = raw
                fx.update({k: float(data.get(k, fx[k])) for k in fx})
        except (OSError, ValueError, TypeError):
            pass
    if "lim_thresh" not in data and float(data.get("limiter") or 0) > 1:
        amt = max(0.0, min(1.0, float(data["limiter"]) / 100.0))
        fx["lim_on"] = 1.0
        fx["lim_thresh"] = round(-0.3 - 18.0 * amt, 2)
        fx["lim_ceil"] = -0.1
        fx["lim_rel"] = 60.0
        fx["lim_gain"] = round(6.0 * amt, 2)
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
    return any(layer_has(fid, clip, k) for k in LAYER_KINDS) or _source_path(fid, clip).is_file()


def default_layers() -> dict:
    return {
        "preset": "clean",
        "layers": [dict(LAYER_DEFAULTS[k]) for k in LAYER_KINDS],
    }


def load_layers(fid: str, clip: str) -> dict:
    data = default_layers()
    p = _layers_path(fid, clip)
    if p.is_file():
        try:
            raw = json.loads(p.read_text(encoding="utf-8"))
            if isinstance(raw, dict):
                if raw.get("preset"):
                    data["preset"] = str(raw["preset"])
                by_id = {str(row.get("id")): row for row in (raw.get("layers") or []) if isinstance(row, dict)}
                layers = []
                for kind in LAYER_KINDS:
                    row = dict(LAYER_DEFAULTS[kind])
                    src = by_id.get(kind) or {}
                    row["name"] = str(src.get("name") or "")
                    row["gain"] = float(src.get("gain", row["gain"]))
                    row["mute"] = 1.0 if src.get("mute") else 0.0
                    row["library_id"] = str(src.get("library_id") or "")
                    layers.append(row)
                data["layers"] = layers
        except (OSError, ValueError, TypeError):
            pass
    _migrate_source(fid, clip, data)
    return data


def save_layers(fid: str, clip: str, data: dict) -> dict:
    out = default_layers()
    if data.get("preset"):
        out["preset"] = str(data["preset"])
    incoming = {str(row.get("id")): row for row in (data.get("layers") or []) if isinstance(row, dict)}
    layers = []
    for kind in LAYER_KINDS:
        row = dict(LAYER_DEFAULTS[kind])
        src = incoming.get(kind) or {}
        row["name"] = str(src.get("name") or row["name"])
        row["gain"] = float(src.get("gain", row["gain"]))
        row["mute"] = 1.0 if src.get("mute") else 0.0
        row["library_id"] = str(src.get("library_id") or "")
        layers.append(row)
    out["layers"] = layers
    dest = draft_sound_dir(fid, clip)
    dest.mkdir(parents=True, exist_ok=True)
    _layers_path(fid, clip).write_text(json.dumps(out, indent=2), encoding="utf-8")
    return out


def _migrate_source(fid: str, clip: str, data: dict) -> None:
    src = _source_path(fid, clip)
    dest = _layer_wav(fid, clip, "import")
    if src.is_file() and not dest.is_file():
        dest.write_bytes(src.read_bytes())
        name = ""
        meta = _meta_path(fid, clip)
        if meta.is_file():
            try:
                name = str(json.loads(meta.read_text(encoding="utf-8")).get("name") or "")
            except (OSError, ValueError):
                name = ""
        for row in data["layers"]:
            if row["id"] == "import":
                row["name"] = name or "source.wav"
        save_layers(fid, clip, data)


def layer_has(fid: str, clip: str, kind: str) -> bool:
    if kind == "library":
        layers = load_layers(fid, clip)
        row = next((r for r in layers["layers"] if r["id"] == "library"), None)
        return bool(row and row.get("library_id") and library_path(str(row["library_id"])))
    return _layer_wav(fid, clip, kind).is_file() or (kind == "import" and _source_path(fid, clip).is_file())


def layer_samples(fid: str, clip: str, row: dict) -> tuple[np.ndarray, int] | None:
    kind = str(row.get("kind") or "")
    if kind == "library":
        p = library_path(str(row.get("library_id") or ""))
        if p is None:
            return None
        return read_wav(p)
    p = _layer_wav(fid, clip, kind)
    if p.is_file():
        return read_wav(p)
    if kind == "import" and _source_path(fid, clip).is_file():
        return read_wav(_source_path(fid, clip))
    return None


def mix_layer_samples(fid: str, clip: str) -> tuple[np.ndarray, int]:
    layers = load_layers(fid, clip)
    waves: list[np.ndarray] = []
    for row in layers["layers"]:
        if row.get("mute"):
            continue
        got = layer_samples(fid, clip, row)
        if got is None:
            continue
        samples, _sr = got
        gain = 10.0 ** (float(row.get("gain", 0.0)) / 20.0)
        waves.append(samples.astype(np.float32) * gain)
    if not waves:
        raise ValueError("No sound on this clip yet. Record, import, or pick a library hit.")
    n = max(w.size for w in waves)
    mix = np.zeros(n, dtype=np.float32)
    for w in waves:
        mix[: w.size] += w
    peak = float(np.max(np.abs(mix))) if mix.size else 0.0
    if peak > 1.0:
        mix /= peak
    return mix, RATE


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
    try:
        return mix_layer_samples(fid, clip)
    except ValueError:
        pass
    src = _source_path(fid, clip)
    if src.is_file():
        return read_wav(src)
    p = hint_wav(fid, clip, slot) or voice_wav(fid, key)
    if p is not None:
        return read_wav(p)
    raise ValueError("No sound on this clip yet. Record, import, pick a library hit, or use a fighter voice.")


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
    layers = load_layers(fid, clip)
    stamp = 0
    play = mix if mix.is_file() else src
    if play.is_file():
        stamp = int(play.stat().st_mtime_ns)
    name = ""
    meta = _meta_path(fid, clip)
    if meta.is_file():
        try:
            name = str(json.loads(meta.read_text(encoding="utf-8")).get("name") or "")
        except (OSError, ValueError):
            name = ""
    filled = []
    layer_out = []
    for row in layers["layers"]:
        item = dict(row)
        kind = item["id"]
        has = layer_has(fid, clip, kind)
        item["has"] = has
        if has:
            filled.append(item.get("name") or kind)
            if kind != "library":
                p = _layer_wav(fid, clip, kind)
                if p.is_file():
                    item["url"] = f"/sound/{fid}/{clip}/{kind}.wav?v={int(p.stat().st_mtime_ns)}"
                elif kind == "import" and src.is_file():
                    item["url"] = f"/sound/{fid}/{clip}/source.wav?v={int(src.stat().st_mtime_ns)}"
            else:
                lib = library_path(str(item.get("library_id") or ""))
                if lib is not None:
                    item["url"] = f"/library/{item['library_id']}.wav"
                    item["name"] = item["name"] or next((x["name"] for x in library_index() if x["id"] == item["library_id"]), item["library_id"])
        layer_out.append(item)
    if not name:
        name = " + ".join(filled) if filled else ""
    raw = load_fighter_raw(fid) or {}
    clip_raw = ((raw.get("clips") or {}).get(clip) or {})
    live = str(clip_raw.get("sound") or "")
    return {
        "has": bool(filled) or src.is_file() or bool(live),
        "name": name,
        "fx": fx,
        "preset": layers.get("preset") or "clean",
        "presets": presets(),
        "layers": layer_out,
        "library": library_index(),
        "source_url": f"/sound/{fid}/{clip}/source.wav?v={stamp}" if src.is_file() else "",
        "mix_url": f"/sound/{fid}/{clip}/mix.wav?v={stamp}" if (mix.is_file() or has_source(fid, clip)) else "",
        "live": live,
        "voice": list_voice(fid),
        "hint": hint_for(fid, clip, slot),
    }


def resolve_sound_file(fid: str, clip: str, which: str) -> Path | None:
    if which in LAYER_KINDS:
        p = _layer_wav(fid, clip, which)
        if p.is_file():
            return p
        if which == "import":
            src = _source_path(fid, clip)
            return src if src.is_file() else None
        return None
    if which == "source":
        p = _source_path(fid, clip)
        if p.is_file():
            return p
        imp = _layer_wav(fid, clip, "import")
        return imp if imp.is_file() else None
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


def write_source(fid: str, clip: str, data: bytes, name: str = "", layer: str = "import") -> dict:
    kind = layer if layer in LAYER_KINDS and layer != "library" else "import"
    samples, sr = decode_audio(data)
    if samples is None or samples.size == 0:
        raise ValueError("Could not read that audio file. Use WAV, or a file the browser can decode.")
    dest = draft_sound_dir(fid, clip)
    dest.mkdir(parents=True, exist_ok=True)
    wav = encode_wav(samples, sr)
    _layer_wav(fid, clip, kind).write_bytes(wav)
    if kind == "import":
        _source_path(fid, clip).write_bytes(wav)
        _meta_path(fid, clip).write_text(json.dumps({"name": name or "import.wav"}), encoding="utf-8")
    layers = load_layers(fid, clip)
    for row in layers["layers"]:
        if row["id"] == kind:
            row["name"] = name or ("Mic take" if kind == "record" else "Imported")
            row["mute"] = 0.0
    save_layers(fid, clip, layers)
    save_fx(fid, clip, load_fx(fid, clip))
    bake_mix(fid, clip)
    publish_sound(fid, clip)
    return clip_sound_info(fid, clip)


def set_layer(fid: str, clip: str, payload: dict, slot: dict | None = None) -> dict:
    layers = load_layers(fid, clip)
    kind = str(payload.get("layer") or payload.get("id") or "")
    if kind not in LAYER_KINDS:
        raise ValueError("Layer must be record, import, or library.")
    for row in layers["layers"]:
        if row["id"] != kind:
            continue
        if "gain" in payload:
            row["gain"] = float(payload["gain"])
        if "mute" in payload:
            row["mute"] = 1.0 if payload["mute"] else 0.0
        if kind == "library" and "library_id" in payload:
            lid = str(payload.get("library_id") or "")
            if lid and library_path(lid) is None:
                raise ValueError("That library sound is missing.")
            row["library_id"] = lid
            hit = next((x for x in library_index() if x["id"] == lid), None)
            row["name"] = hit["name"] if hit else lid
            row["mute"] = 0.0 if lid else row["mute"]
        if payload.get("clear"):
            row["name"] = ""
            row["library_id"] = ""
            p = _layer_wav(fid, clip, kind)
            if p.is_file():
                p.unlink()
            if kind == "import":
                src = _source_path(fid, clip)
                if src.is_file():
                    src.unlink()
    if payload.get("preset"):
        pid = str(payload["preset"])
        layers["preset"] = pid
        if payload.get("apply_preset"):
            extra = preset_fx(pid)
            fx = default_fx() if pid == "clean" else load_fx(fid, clip)
            if extra:
                fx.update(extra)
            save_fx(fid, clip, fx)
    save_layers(fid, clip, layers)
    try:
        bake_mix(fid, clip)
        publish_sound(fid, clip)
    except ValueError:
        pass
    return clip_sound_info(fid, clip, slot)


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
    try:
        samples, sr = mix_layer_samples(fid, clip)
    except ValueError:
        src = _source_path(fid, clip)
        if not src.is_file():
            return None
        samples, sr = read_wav(src)
    fx = load_fx(fid, clip)
    layers = load_layers(fid, clip)
    mixed = apply_fx(samples, sr, fx, layers.get("preset") or "clean")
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


def preview_wav(fid: str, clip: str, fx: dict | None = None, slot: dict | None = None, key: str = "", preset: str = "") -> bytes:
    samples, sr = load_clip_samples(fid, clip, slot, key)
    pid = preset or load_layers(fid, clip).get("preset") or "clean"
    mixed = apply_fx(samples, sr, fx or load_fx(fid, clip), pid)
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


def _resample_len(x: np.ndarray, n: int) -> np.ndarray:
    n = max(1, int(n))
    if n == x.size:
        return x.astype(np.float32, copy=False)
    old = np.linspace(0.0, 1.0, x.size, endpoint=False)
    new = np.linspace(0.0, 1.0, n, endpoint=False)
    return np.interp(new, old, x.astype(np.float32)).astype(np.float32)


def _wsola(x: np.ndarray, n_out: int, sr: int) -> np.ndarray:
    """Change duration to n_out samples while keeping pitch."""
    x = np.asarray(x, dtype=np.float32)
    n_in = int(x.size)
    n_out = max(1, int(n_out))
    if n_in < 96 or abs(n_out - n_in) <= 2:
        return _resample_len(x, n_out)
    win = max(64, int(round(0.03 * sr)))
    if win % 2:
        win += 1
    hop_s = max(8, win // 4)
    hop_a = hop_s / (n_out / float(n_in))
    window = np.hanning(win).astype(np.float32)
    delta = max(4, hop_s // 2)
    pad = win + delta + 4
    src = np.pad(x, (pad, pad + win))
    n_frames = int(math.ceil(n_out / hop_s)) + 3
    y = np.zeros(n_frames * hop_s + win + pad, dtype=np.float32)
    wacc = np.zeros_like(y)
    frame = src[pad:pad + win] * window
    y[:win] += frame
    wacc[:win] += window
    pos_s = hop_s
    pos_a = float(pad) + hop_a
    ov = win - hop_s
    prev = frame
    for _ in range(n_frames):
        center = int(round(pos_a))
        lo = max(0, center - delta)
        hi = min(src.size - win, center + delta + 1)
        if hi <= lo:
            break
        target = prev[hop_s:]
        region = src[lo:hi + ov]
        if region.size >= ov and target.size:
            corr = np.correlate(region, target, mode="valid")
            c = lo + int(np.argmax(corr)) if corr.size else lo
        else:
            c = lo
        frame = src[c:c + win] * window
        y[pos_s:pos_s + win] += frame
        wacc[pos_s:pos_s + win] += window
        prev = frame
        pos_s += hop_s
        pos_a += hop_a
        if pos_s >= n_out:
            break
    nz = wacc > 1e-6
    y[nz] /= wacc[nz]
    out = y[:n_out]
    if out.size < n_out:
        out = np.pad(out, (0, n_out - out.size))
    return out.astype(np.float32)


def _pitch_speed(x: np.ndarray, sr: int, semitones: float, speed: float) -> np.ndarray:
    st = max(-12.0, min(12.0, float(semitones)))
    sp = max(0.5, min(2.0, float(speed) if speed else 1.0))
    if abs(st) < 0.05 and abs(sp - 1.0) < 0.01:
        return x
    pitch_ratio = 2.0 ** (st / 12.0)
    pitched = _resample_len(x, max(1, int(round(x.size / pitch_ratio))))
    n_out = max(1, int(round(x.size / sp)))
    if abs(pitched.size - n_out) <= 2:
        return _resample_len(pitched, n_out)
    return _wsola(pitched, n_out, sr)


def apply_fx(samples: np.ndarray, sr: int, fx: dict, preset: str = "clean") -> np.ndarray:
    x = samples.astype(np.float32)
    x = _voice_color(x, sr, preset)
    vol = float(fx.get("volume", 0.0))
    x *= 10.0 ** (vol / 20.0)
    x = _pitch_speed(x, sr, float(fx.get("pitch", 0.0)), float(fx.get("speed", 1.0)))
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
    x = _brickwall_limiter(
        x,
        sr,
        float(fx.get("lim_on", 0.0)),
        float(fx.get("lim_thresh", 0.0)),
        float(fx.get("lim_ceil", -0.3)),
        float(fx.get("lim_rel", 80.0)),
        float(fx.get("lim_gain", 0.0)),
    )
    return x.astype(np.float32)


def _voice_color(x: np.ndarray, sr: int, preset: str) -> np.ndarray:
    pid = str(preset or "clean")
    if pid == "clean":
        return x
    if pid == "radio":
        x = _shelf_or_peak(x, sr, 280.0, -10.0, "low")
        x = _shelf_or_peak(x, sr, 2800.0, -8.0, "high")
        return np.tanh(x * 1.8).astype(np.float32)
    if pid == "phone":
        x = _shelf_or_peak(x, sr, 400.0, -14.0, "low")
        x = _shelf_or_peak(x, sr, 2600.0, -10.0, "high")
        return np.tanh(x * 1.4).astype(np.float32)
    if pid == "megaphone":
        x = _shelf_or_peak(x, sr, 900.0, 8.0, "peak")
        return np.clip(np.tanh(x * 2.4) * 0.95, -0.95, 0.95).astype(np.float32)
    if pid == "robot":
        step = max(2, int(sr / 5500))
        y = x.copy()
        for i in range(0, y.size, step):
            y[i:i + step] = y[i]
        t = np.arange(y.size, dtype=np.float32) / float(sr)
        ring = np.sin(2.0 * math.pi * 38.0 * t)
        return (y * 0.72 + y * ring * 0.28).astype(np.float32)
    if pid == "whisper":
        rng = np.random.default_rng(11)
        breath = rng.uniform(-1.0, 1.0, x.size).astype(np.float32)
        breath = _shelf_or_peak(breath, sr, 1800.0, 8.0, "high")
        x = _shelf_or_peak(x, sr, 200.0, -12.0, "low")
        return (x * 0.62 + breath * 0.12).astype(np.float32)
    return x


def _brickwall_limiter(
    x: np.ndarray,
    sr: int,
    on: float,
    thresh_db: float,
    ceil_db: float,
    release_ms: float,
    makeup_db: float,
) -> np.ndarray:
    x = x.astype(np.float32, copy=False)
    if float(on) < 0.5:
        return np.clip(x, -1.0, 1.0)
    thresh_db = max(-24.0, min(0.0, float(thresh_db)))
    ceil_db = max(-6.0, min(0.0, float(ceil_db)))
    release_ms = max(10.0, min(400.0, float(release_ms)))
    makeup_db = max(0.0, min(12.0, float(makeup_db)))
    thresh = 10.0 ** (thresh_db / 20.0)
    ceil = 10.0 ** (ceil_db / 20.0)
    makeup = 10.0 ** (makeup_db / 20.0)
    look = max(1, int(0.004 * sr))
    absx = np.abs(x)
    pad = np.pad(absx, (0, look), mode="constant")
    fut = pad[: x.size].copy()
    for k in range(1, look + 1):
        np.maximum(fut, pad[k:k + x.size], out=fut)
    env = 0.0
    rel = math.exp(-1.0 / max(1.0, (release_ms / 1000.0) * sr))
    y = np.empty_like(x)
    for i, peak in enumerate(fut):
        pk = float(peak)
        env = pk if pk > env else rel * env + (1.0 - rel) * pk
        gain = (thresh / env) if env > thresh and env > 1e-8 else 1.0
        y[i] = x[i] * gain
    y *= makeup
    return np.clip(y, -ceil, ceil)
