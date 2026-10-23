"""Cheap / free FLUX backends. SDXL Turbo on this PC cannot lock a fighter.

Priority:
  1. fal-ai/flux/schnell (+ redux img2img) if FAL_KEY is set — about $0.003 a picture
  2. AI Horde FLUX schnell — free, no card, queued on volunteer GPUs
     https://github.com/Haidra-Org/AI-Horde
"""
from __future__ import annotations

import base64
import io
import json
import ssl
import time
import urllib.error
import urllib.request
from pathlib import Path

import certifi

_SSL = ssl.create_default_context(cafile=certifi.where())

HORDE = "https://aihorde.net/api/v2"
AGENT = "SyndicateForge:1.0:local-fighter-factory"
FAL_TXT = "https://fal.run/fal-ai/flux/schnell"
FAL_IMG = "https://fal.run/fal-ai/flux/schnell/redux"
FAL_EDIT = "https://fal.run/fal-ai/flux-2/flash/edit"
# FLUX.2's own guide: 2.5 is the default, 3.5–4 follows an illustrated prompt.
# 7.5 made the edit cling to the reference stance and the cel never moved.
CLIP_GUIDANCE = 3.5
CLIP_SIZE = (1024, 1024)


def _named_key(cfg: dict, *names: str) -> str:
    import policy

    for name in names:
        raw = str(cfg.get(name) or "").strip()
        if raw:
            return raw
        found = policy.load_named_key(name)
        if found:
            return found
    return ""


def _http_json(url: str, method: str = "GET", payload: dict | None = None, headers: dict | None = None, timeout: float = 45.0) -> dict:
    data = None if payload is None else json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Content-Type", "application/json")
    req.add_header("Client-Agent", AGENT)
    req.add_header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) SyndicateForge/1.0")
    for k, v in (headers or {}).items():
        req.add_header(k, v)
    try:
        with urllib.request.urlopen(req, timeout=timeout, context=_SSL) as res:
            raw = res.read()
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="replace")[:800]
        low = detail.lower()
        if "TOP_UP" in detail or "User is locked" in detail:
            raise RuntimeError(
                "fal account needs credit (TOP_UP). Add funds at https://fal.ai/dashboard then redraw."
            ) from exc
        if "content_policy" in low or "content policy" in low or "safety" in low:
            raise RuntimeError(
                "fal refused the write-up (content filter). Edit the concept: drop self-harm, "
                "suicide, or 'end it' language, then press ENTER to retry."
            ) from exc
        raise RuntimeError("image server %s: %s" % (exc.code, detail[:180] or exc.reason)) from exc
    except urllib.error.URLError as exc:
        raise RuntimeError(
            "fal connection dropped (%s). Add credit at fal.ai/dashboard if the account is new." % exc.reason
        ) from exc
    if not raw:
        return {}
    return json.loads(raw.decode("utf-8"))


def _download(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": AGENT})
    with urllib.request.urlopen(req, timeout=60, context=_SSL) as res:
        return res.read()


def _data_url(path: Path) -> str:
    from PIL import Image

    im = Image.open(path).convert("RGBA")
    im.thumbnail((768, 768), Image.Resampling.LANCZOS)
    buf = io.BytesIO()
    im.save(buf, format="PNG")
    return "data:image/png;base64," + base64.b64encode(buf.getvalue()).decode("ascii")


def _clip_seed(seed) -> int:
    import secrets

    if seed is None:
        return secrets.randbelow(2**31 - 1)
    return int(seed) & 0x7FFFFFFF


def _png_from_any(blob: bytes) -> bytes:
    if blob[:8] == b"\x89PNG\r\n\x1a\n":
        return blob
    from PIL import Image

    im = Image.open(io.BytesIO(blob)).convert("RGBA")
    out = io.BytesIO()
    im.save(out, format="PNG")
    return out.getvalue()


def _snap(n: int) -> int:
    n = max(512, min(1024, int(n)))
    return (n // 64) * 64


def fal_available(cfg: dict) -> bool:
    return bool(_named_key(cfg, "FAL_KEY", "FAL_API_KEY"))


def _fal_image(data: dict) -> bytes:
    images = data.get("images") or []
    if not images:
        raise RuntimeError("fal returned no image")
    row = images[0]
    if row.get("url"):
        return _png_from_any(_download(str(row["url"])))
    b64 = str(row.get("b64_json") or "")
    if b64:
        return _png_from_any(base64.b64decode(b64))
    raise RuntimeError("fal image had no url")


def _fal_txt(cfg: dict, prompt: str, size: tuple[int, int], seed: int) -> bytes:
    key = _named_key(cfg, "FAL_KEY", "FAL_API_KEY")
    if not key:
        raise RuntimeError("Set FAL_KEY in tools/forge/secrets.env")
    w, h = _snap(size[0]), _snap(size[1])
    headers = {"Authorization": "Key " + key}
    payload = {
        "prompt": prompt,
        "image_size": {"width": w, "height": h},
        "num_inference_steps": 4,
        "num_images": 1,
        "output_format": "png",
        "enable_safety_checker": False,
        "seed": seed,
    }
    return _fal_image(_http_json(FAL_TXT, "POST", payload, headers, timeout=90.0))


def clip_refs(refs: list, purpose: str) -> list:
    """FLUX.2 edit preserves every attached image.

    A clip used to send the identity and the previous cel. The model kept both,
    so every attack came back as a copy of the last pose. Clips send the identity only.
    The new pose is the prompt.
    """
    if purpose == "clip":
        return list(refs[:1])
    return list(refs)


def _fal_edit(cfg: dict, prompt: str, refs: list[Path], size: tuple[int, int], seed: int, guidance: float = 3.5) -> bytes:
    """Identity lock: edit identity.png into this cel (~$0.01 at 1MP in + 1MP out)."""
    key = _named_key(cfg, "FAL_KEY", "FAL_API_KEY")
    if not key:
        raise RuntimeError("Set FAL_KEY in tools/forge/secrets.env")
    w, h = _snap(size[0]), _snap(size[1])
    headers = {"Authorization": "Key " + key}
    urls = [_data_url(p) for p in refs[:4] if p and Path(p).is_file()]
    if not urls:
        raise RuntimeError("edit needs a reference image")
    payload = {
        "prompt": prompt,
        "image_urls": urls,
        "image_size": {"width": w, "height": h},
        "num_images": 1,
        "output_format": "png",
        "enable_safety_checker": False,
        "enable_prompt_expansion": False,
        "guidance_scale": guidance,
        "seed": seed,
    }
    return _fal_image(_http_json(FAL_EDIT, "POST", payload, headers, timeout=90.0))


def _fal_bytes(
    cfg: dict,
    prompt: str,
    refs: list[Path],
    size: tuple[int, int],
    seed: int | None = None,
    purpose: str = "",
) -> bytes:
    import policy

    if policy.gens_stopped():
        raise RuntimeError("Image drawing was cancelled.")
    seed_n = _clip_seed(seed)
    use_edit = bool(refs) and purpose != "design"
    if use_edit:
        try:
            edit_size = CLIP_SIZE if purpose == "clip" else size
            guidance = CLIP_GUIDANCE if purpose == "clip" else 3.5
            return _fal_edit(
                cfg, prompt, clip_refs(refs, purpose), edit_size, seed_n, guidance=guidance,
            )
        except RuntimeError as exc:
            msg = str(exc).lower()
            # A clip with no reference is a different person. Do not fall through to text-to-image.
            if purpose == "clip" or "content filter" in msg or "content_policy" in msg or "credit" in msg or "top_up" in msg:
                raise
    return _fal_txt(cfg, prompt, size, seed_n)


def _horde_key(cfg: dict) -> str:
    return _named_key(cfg, "HORDE_API_KEY", "HORDE_KEY") or "0000000000"


def _horde_model(cfg: dict) -> str:
    forced = str(cfg.get("image_model") or "").strip()
    generic = forced.lower().replace(" ", "").replace("_", "-")
    auto = (not forced) or ("turbo" in generic) or generic in (
        "flux.1-schnell", "flux1schnell", "flux-schnell", "fluxschnell", "flux",
    )
    if forced and not auto:
        return forced
    try:
        rows = _http_json(HORDE + "/status/models?type=image", timeout=15.0)
    except Exception:
        return "Flux.1-Schnell fp8 (Compact)"
    if not isinstance(rows, list):
        return "Flux.1-Schnell fp8 (Compact)"
    flux = []
    for row in rows:
        name = str((row or {}).get("name") or "")
        count = int((row or {}).get("count") or 0)
        if "flux" in name.lower() and "schnell" in name.lower() and count > 0:
            flux.append((count, name))
    flux.sort(reverse=True)
    return flux[0][1] if flux else "Flux.1-Schnell fp8 (Compact)"


def _horde_bytes(cfg: dict, prompt: str, refs: list[Path], size: tuple[int, int], on_wait=None) -> bytes:
    w, h = _snap(size[0]), _snap(size[1])
    model = _horde_model(cfg)
    payload = {
        "prompt": prompt + " ### photorealistic, 3d render, extra people, text, watermark, stick figure, cyan lines",
        "params": {
            "sampler_name": "k_euler",
            "cfg_scale": 1.0,
            "steps": 8,
            "width": w,
            "height": h,
            "karras": False,
            "n": 1,
            "denoising_strength": (0.62 if "grid" in prompt.lower() else 0.38) if refs else 1.0,
        },
        "nsfw": False,
        "censor_nsfw": True,
        "trusted_workers": False,
        "slow_workers": True,
        "models": [model],
        "r2": True,
        "replacement_filter": True,
        "shared": False,
    }
    if refs:
        payload["source_image"] = base64.b64encode(Path(refs[0]).read_bytes()).decode("ascii")
        payload["source_processing"] = "img2img"
    headers = {"apikey": _horde_key(cfg)}
    try:
        started = _http_json(HORDE + "/generate/async", "POST", payload, headers, timeout=30.0)
    except RuntimeError:
        if not refs:
            raise
        payload.pop("source_image", None)
        payload.pop("source_processing", None)
        payload["params"]["denoising_strength"] = 1.0
        started = _http_json(HORDE + "/generate/async", "POST", payload, headers, timeout=30.0)
    job_id = str(started.get("id") or "")
    if not job_id:
        raise RuntimeError("AI Horde did not accept the picture: %s" % (started.get("message") or started))
    deadline = time.time() + float(cfg.get("image_timeout_sec") or 240)
    while time.time() < deadline:
        import policy

        if policy.gens_stopped():
            try:
                _http_json(HORDE + "/generate/status/" + job_id, method="DELETE", headers=headers, timeout=10.0)
            except Exception:
                pass
            raise RuntimeError("Image drawing was cancelled.")
        snap = _http_json(HORDE + "/generate/check/" + job_id, headers=headers, timeout=15.0)
        if snap.get("done") or int(snap.get("finished") or 0) >= 1:
            break
        if on_wait is not None:
            try:
                on_wait(
                    "AI Horde FLUX queue %s, wait ~%ss"
                    % (snap.get("queue_position", "?"), snap.get("wait_time", "?")),
                    time.time() - (deadline - float(cfg.get("image_timeout_sec") or 240)),
                )
            except Exception:
                pass
        time.sleep(3.0)
    else:
        try:
            _http_json(HORDE + "/generate/status/" + job_id, method="DELETE", headers=headers, timeout=10.0)
        except Exception:
            pass
        raise TimeoutError("AI Horde stayed in queue")
    status = _http_json(HORDE + "/generate/status/" + job_id, headers=headers, timeout=30.0)
    gens = status.get("generations") or []
    if not gens:
        raise RuntimeError("AI Horde finished with no picture: %s" % (status.get("faulted") or status.get("message") or "empty"))
    row = gens[0]
    img = str(row.get("img") or "")
    if img.startswith("http"):
        return _png_from_any(_download(img))
    if img:
        return _png_from_any(base64.b64decode(img))
    raise RuntimeError("AI Horde image was empty")


def _pollinations_bytes(prompt: str, size: tuple[int, int]) -> bytes:
    """Last-resort free Flux. No key. https://github.com/pollinations/pollinations"""
    from urllib.parse import quote

    w, h = _snap(size[0]), _snap(size[1])
    url = (
        "https://image.pollinations.ai/prompt/%s?model=flux&width=%d&height=%d&nologo=true&enhance=false"
        % (quote(prompt[:800], safe=""), w, h)
    )
    req = urllib.request.Request(url, headers={"User-Agent": AGENT})
    with urllib.request.urlopen(req, timeout=90, context=_SSL) as res:
        return _png_from_any(res.read())


def _real_horde_key(cfg: dict) -> bool:
    return _horde_key(cfg) != "0000000000"


def draw(
    cfg: dict,
    prompt: str,
    refs: list[Path],
    size: tuple[int, int],
    on_wait=None,
    seed: int | None = None,
    purpose: str = "",
) -> bytes:
    preset = str(cfg.get("preset") or "")
    if preset == "fal" or (preset in ("flux", "horde", "flux_free") and fal_available(cfg)):
        return _fal_bytes(cfg, prompt, refs, size, seed=seed, purpose=purpose)
    try:
        if on_wait is not None and not _real_horde_key(cfg):
            try:
                on_wait("AI Horde FLUX (anonymous — register a free key at aihorde.net for a shorter queue)", 0)
            except Exception:
                pass
        return _horde_bytes(cfg, prompt, refs, size, on_wait=on_wait)
    except TimeoutError:
        raise
    except Exception as exc:
        if on_wait is not None:
            try:
                on_wait("Horde missed (%s). Pollinations Flux is last resort and may drift." % exc, 0)
            except Exception:
                pass
        return _pollinations_bytes(prompt, size)
