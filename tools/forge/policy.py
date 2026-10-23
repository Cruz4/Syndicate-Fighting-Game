"""Config, key file, and the text gate that runs before any image call."""
from __future__ import annotations

import json
import os
import re
from pathlib import Path

from paths import HERE

CONFIG_PATH = HERE / "config.json"
SECRETS_PATH = HERE / "secrets.env"
BLOCK_PATH = HERE / "blocklist.txt"
STOP_PATH = HERE / "STOP_GENS"
_PAUSE_PRESETS = ("paused", "off", "stop")

_AGE = re.compile(r"\b([0-9]|1[0-7])\s*(yo|yrs?|years?\s*old)\b", re.I)


def load_config() -> dict:
    data = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
    local = HERE / "config.local.json"
    if local.is_file():
        overlay = json.loads(local.read_text(encoding="utf-8"))
        if isinstance(overlay, dict):
            data.update(overlay)
            if isinstance(overlay.get("http"), dict):
                data["http"] = {**(data.get("http") or {}), **overlay["http"]}
    data.setdefault("preset", "openai")
    data.setdefault("base_url", "https://api.openai.com/v1")
    data.setdefault("image_model", "gpt-image-2.5-sunburst")
    data.setdefault("image_quality", "medium")
    data.setdefault("director_base_url", data.get("base_url"))
    data.setdefault("director_model", "gpt-4.1-mini")
    data.setdefault("review_model", data.get("director_model"))
    data.setdefault("plan_with_ai", True)
    data.setdefault("http", {})
    if data.get("preset") == "http" and "director_offline" not in data:
        data["director_offline"] = True
    if data.get("preset") == "http":
        data.setdefault("local_speed", False)
        data.setdefault("local_design_size", [768, 768])
        data.setdefault("local_design_steps", 2 if data.get("local_speed") else 4)
        data.setdefault("local_clip_size", [768, 768] if data.get("local_speed") else [1024, 1024])
        data.setdefault("local_clip_steps", 2 if data.get("local_speed") else 6)
        # One picture may take 90 s+ when Sprite Studio shares the GPU; a busy GPU is waited for,
        # not counted as a failed move.
        data.setdefault("image_timeout_sec", 240)
        data.setdefault("local_gpu_wait_sec", 600)
    if data.get("preset") in ("horde", "fal", "flux", "flux_free"):
        data.setdefault("director_offline", True)
        data.setdefault("image_timeout_sec", 240)
        data.setdefault("local_design_size", [1024, 1024])
        data.setdefault("local_clip_size", [1024, 1024])
    return data


def load_key() -> str:
    return load_named_key("IMAGE_API_KEY") or os.environ.get("IMAGE_API_KEY", "").strip()


def load_named_key(name: str) -> str:
    for path in (SECRETS_PATH, HERE / "secrets.env.example"):
        found = _key_in(path, name)
        if found:
            return found
    return os.environ.get(name, "").strip()


def _key_in(path: Path, name: str = "IMAGE_API_KEY") -> str:
    if not path.is_file():
        return ""
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        if k.strip() == name:
            return v.strip().strip('"').strip("'")
    return ""


def key_set() -> bool:
    return load_key() != ""


def gens_stopped() -> bool:
    """True when the player hit cancel-all. Checked on every picture, even mid-batch."""
    return STOP_PATH.is_file()


def pause_drawing() -> None:
    """Hard stop: no new pictures until allow_drawing() or the player starts a fighter again."""
    STOP_PATH.write_text("stopped\n", encoding="utf-8")
    local = HERE / "config.local.json"
    data: dict = {}
    if local.is_file():
        try:
            loaded = json.loads(local.read_text(encoding="utf-8"))
        except json.JSONDecodeError:
            loaded = {}
        if isinstance(loaded, dict):
            data = loaded
    preset = str(data.get("preset") or "")
    if preset and preset not in _PAUSE_PRESETS and not data.get("preset_before_pause"):
        data["preset_before_pause"] = preset
    data["preset"] = "paused"
    local.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")


def allow_drawing() -> None:
    """Lift the cancel-all lock when the player starts or retries a fighter."""
    if STOP_PATH.is_file():
        try:
            STOP_PATH.unlink()
        except OSError:
            pass
    local = HERE / "config.local.json"
    if not local.is_file():
        return
    try:
        data = json.loads(local.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return
    if not isinstance(data, dict):
        return
    if str(data.get("preset") or "") not in _PAUSE_PRESETS:
        return
    prev = str(data.pop("preset_before_pause", "") or "")
    if not prev or prev in _PAUSE_PRESETS:
        if load_key():
            prev = "openai"
        else:
            prev = "fal" if load_named_key("FAL_KEY") or load_named_key("FAL_API_KEY") else "horde"
    data["preset"] = prev
    local.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")


def _blocked_words() -> list[str]:
    if not BLOCK_PATH.is_file():
        return []
    out = []
    for line in BLOCK_PATH.read_text(encoding="utf-8").splitlines():
        w = line.strip().lower()
        if w and not w.startswith("#"):
            out.append(w)
    return out


def local_block(text: str) -> str:
    low = text.lower()
    if _AGE.search(low):
        return "a minor"
    for word in _blocked_words():
        if re.search(r"\b" + re.escape(word) + r"\b", low):
            return word
    return ""


def moderate(text: str, cfg: dict | None = None) -> str:
    """Return an error string, or '' if the text may be drawn."""
    hit = local_block(text)
    if hit:
        return "That description is not allowed (%s)." % hit
    cfg = cfg or load_config()
    if cfg.get("director_offline"):
        return ""
    if cfg.get("preset") == "http" and not str(cfg.get("director_base_url") or "").startswith("https://api.openai.com"):
        return ""
    key = load_key()
    if not key:
        return ""
    try:
        from openai import OpenAI
    except ImportError:
        return ""
    try:
        client = OpenAI(api_key=key, base_url=cfg.get("director_base_url") or None)
        result = client.moderations.create(model="omni-moderation-latest", input=text)
        row = result.results[0]
        cats = row.categories
        sexual = bool(getattr(cats, "sexual", False) or getattr(cats, "sexual_minors", False))
        hate = bool(getattr(cats, "hate", False) or getattr(cats, "harassment", False))
        if sexual or hate:
            return "That description was refused by the safety check."
    except Exception:
        return ""
    return ""
