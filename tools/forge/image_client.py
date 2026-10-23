"""Image calls. OpenAI is the default. The other presets only change the HTTP call."""
from __future__ import annotations

import base64
import json
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path

import policy
from policy import load_key


def _b64_of(path: Path) -> str:
    return base64.b64encode(Path(path).read_bytes()).decode("ascii")


def _from_b64(raw: str) -> bytes:
    if raw.startswith("data:"):
        raw = raw.split(",", 1)[-1]
    return base64.b64decode(raw)


def _dotted(obj, path: str):
    cur = obj
    for part in path.split("."):
        if part == "":
            continue
        if isinstance(cur, list):
            cur = cur[int(part)]
        elif isinstance(cur, dict):
            cur = cur[part]
        else:
            raise KeyError(path)
    return cur


def _render(template, values: dict):
    raw = json.dumps(template)
    for key, value in values.items():
        raw = raw.replace("{{%s}}" % key, json.dumps("" if value is None else str(value))[1:-1])
    return json.loads(raw)


def _openai_bytes(cfg: dict, prompt: str, refs: list[Path]) -> bytes:
    from openai import OpenAI

    key = load_key()
    if not key:
        raise RuntimeError("Set IMAGE_API_KEY in tools/forge/secrets.env")
    client = OpenAI(api_key=key, base_url=cfg.get("base_url") or None, timeout=float(cfg.get("image_timeout_sec") or 180.0))
    model = cfg.get("image_model") or "gpt-image-2.5-sunburst"
    quality = cfg.get("image_quality") or "medium"
    common = dict(
        model=model,
        prompt=prompt,
        size="1024x1024",
        background="transparent",
        output_format="png",
        quality=quality,
    )
    if refs:
        files = [open(p, "rb") for p in refs if Path(p).is_file()]
        try:
            resp = client.images.edit(image=files, **common)
        finally:
            for f in files:
                f.close()
    else:
        resp = client.images.generate(**common)
    b64 = getattr(resp.data[0], "b64_json", None)
    if not b64:
        raise RuntimeError("OpenAI returned no image")
    return base64.b64decode(b64)


def _http_bytes(
    cfg: dict,
    prompt: str,
    refs: list[Path],
    size: tuple[int, int] | None = None,
    steps: int | None = None,
    pose_path: Path | None = None,
) -> bytes:
    spec = cfg.get("http") or {}
    url = str(spec.get("url") or "").strip()
    if not url:
        raise RuntimeError("http preset needs http.url in tools/forge/config.json")
    key = load_key()
    ref = _b64_of(refs[0]) if refs else ""
    body = _render(spec.get("body") or {"prompt": "{{prompt}}"}, {
        "prompt": prompt,
        "model": cfg.get("image_model") or "",
        "key": key,
        "reference_b64": ref,
        "width": str((size or (1024, 1024))[0]),
        "height": str((size or (1024, 1024))[1]),
    })
    if size:
        body["width"] = int(size[0])
        body["height"] = int(size[1])
    if steps is not None:
        body["steps"] = int(steps)
    if pose_path and Path(pose_path).is_file():
        body["pose_b64"] = _b64_of(Path(pose_path))
    lora = str(cfg.get("lora_path") or "").strip()
    if lora and Path(lora).is_file():
        body["lora_path"] = lora
        body["lora_scale"] = float(cfg.get("lora_scale") or 0.75)
    header = str(spec.get("header") or "Authorization")
    header_value = str(spec.get("header_value") or "Bearer {{key}}").replace("{{key}}", key)
    data = json.dumps(body).encode("utf-8")
    req = urllib.request.Request(url, data=data, method="POST")
    req.add_header("Content-Type", "application/json")
    if header and header_value:
        req.add_header(header, header_value)
    elif header and not header_value:
        pass
    try:
        with urllib.request.urlopen(req, timeout=max(15.0, float(cfg.get("image_timeout_sec") or 45))) as res:
            blob = res.read()
            ctype = res.headers.get("Content-Type", "")
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="replace")[:400]
        if exc.code == 503:
            raise RuntimeError(
                "Local GPU is still finishing the last picture — wait a few seconds and retry."
            ) from exc
        raise RuntimeError(
            "Local image server error %s: %s" % (exc.code, detail or exc.reason)
        ) from exc
    except urllib.error.URLError as exc:
        raise RuntimeError(
            "Local image server is not running. Start tools\\start_forge_local.bat (SD on port 8767)."
        ) from exc
    if "image/" in ctype or (blob[:8] == b"\x89PNG\r\n\x1a\n"):
        return blob
    payload = json.loads(blob.decode("utf-8"))
    path = str(spec.get("response_image") or "data.0.b64_json")
    return _from_b64(str(_dotted(payload, path)))


def _health(url: str) -> dict:
    health = url.replace("/generate", "/health")
    try:
        with urllib.request.urlopen(health, timeout=3) as res:
            data = json.loads(res.read().decode("utf-8"))
    except Exception:
        return {}
    return data if isinstance(data, dict) else {}


WAIT_MARKS = (
    "finishing the last picture",
    "still drawing",
    "not running",
    "model still loading",
    "gpu stayed busy",
    "gpu is busy",
    "restarted mid-picture",
    "stalled",
    "horde stayed in queue",
)


def is_wait_error(message: str) -> bool:
    """True when the picture never got a turn on the GPU. That is not a failed drawing."""
    low = str(message or "").lower()
    return any(mark in low for mark in WAIT_MARKS)


def is_billing_error(message: str) -> bool:
    low = str(message or "").lower()
    return any(
        mark in low
        for mark in (
            "top_up",
            "needs credit",
            "user is locked",
            "payment required",
            "connection dropped",
            "eof occurred",
            "credit_balance_exhausted",
            "insufficient_quota",
            "billing_hard_limit",
        )
    )


def _http_patient(
    cfg: dict,
    prompt: str,
    refs: list[Path],
    size: tuple[int, int] | None,
    steps: int | None,
    pose_path: Path | None,
    on_wait=None,
) -> bytes:
    """One GPU, several programs. Wait for a free turn instead of failing the move.

    Sprite Studio redraws, another fighter, or a restarting server all show up as 503 / busy /
    connection refused. None of those mean this picture was bad, so none of them count as a try.
    """
    spec = cfg.get("http") or {}
    url = str(spec.get("url") or "").strip()
    budget = float(cfg.get("local_gpu_wait_sec") or 600)
    per_pic = max(15.0, float(cfg.get("image_timeout_sec") or 240))
    deadline = time.time() + budget
    started = time.time()
    last = ""
    while True:
        snap = _health(url)
        if snap and snap.get("busy"):
            last = "GPU is busy with another picture (step %s of %s, %.0fs in)" % (
                snap.get("step") or 0, snap.get("steps") or "?", float(snap.get("elapsed_sec") or 0),
            )
        elif snap and not snap.get("ready", True):
            last = "model still loading on the GPU server"
        else:
            try:
                return _run_timed(
                    lambda: _http_bytes(cfg, prompt, refs, size=size, steps=steps, pose_path=pose_path),
                    per_pic,
                )
            except RuntimeError as exc:
                if not is_wait_error(str(exc)):
                    raise
                last = str(exc)
            except (ConnectionError, TimeoutError) as exc:
                # The server restarted under us or the picture ran past the per-picture limit.
                # The GPU is still the only GPU; wait and ask again.
                last = "the GPU server restarted mid-picture or the picture ran long (%s)" % (
                    str(exc) or exc.__class__.__name__
                )
        waited = time.time() - started
        if time.time() >= deadline:
            raise TimeoutError("GPU stayed busy for %d min: %s" % (int(budget // 60), last))
        if on_wait is not None:
            try:
                on_wait(last, waited)
            except Exception:
                pass
        time.sleep(3.0)


def _run_timed(fn, timeout: float) -> bytes:
    box: list[bytes] = []
    err: list[BaseException] = []

    def worker() -> None:
        try:
            box.append(fn())
        except BaseException as exc:  # noqa: BLE001
            err.append(exc)

    thread = threading.Thread(target=worker, name="forge-image-draw", daemon=True)
    thread.start()
    thread.join(timeout)
    if thread.is_alive():
        raise TimeoutError("timed out")
    if err:
        raise err[0]
    if not box:
        raise RuntimeError("image draw returned nothing")
    return box[0]


def _size_from_cfg(cfg: dict, key: str, default: tuple[int, int]) -> tuple[int, int]:
    raw = cfg.get(key)
    if isinstance(raw, (list, tuple)) and len(raw) >= 2:
        return (int(raw[0]), int(raw[1]))
    return default


def draw(
    cfg: dict,
    prompt: str,
    refs: list[Path] | None = None,
    size: tuple[int, int] | None = None,
    steps: int | None = None,
    purpose: str = "",
    pose_path: Path | None = None,
    on_wait=None,
    seed: int | None = None,
) -> bytes:
    refs = [Path(p) for p in (refs or []) if Path(p).is_file()]
    if policy.gens_stopped():
        raise RuntimeError("Image drawing was cancelled. No more pictures will be billed.")
    preset = str(cfg.get("preset") or "openai")
    timeout = float(cfg.get("image_timeout_sec") or 240)
    if preset in ("paused", "off", "stop"):
        raise RuntimeError("Image drawing is paused. No fal calls until the factory is turned back on.")
    if preset in ("horde", "fal", "flux", "flux_free"):
        import flux_client

        size = size or _size_from_cfg(
            cfg,
            "local_design_size" if purpose == "design" else "local_clip_size",
            (1024, 1024),
        )
        return flux_client.draw(cfg, prompt, refs, size, on_wait=on_wait, seed=seed, purpose=purpose)
    if preset == "http":
        if purpose == "design":
            size = size or _size_from_cfg(cfg, "local_design_size", (768, 768))
            steps = steps if steps is not None else int(cfg.get("local_design_steps") or 4)
        elif purpose == "clip":
            size = size or _size_from_cfg(cfg, "local_clip_size", (1024, 1024))
            steps = steps if steps is not None else int(cfg.get("local_clip_steps") or 6)
        return _http_patient(cfg, prompt, refs, size, steps, pose_path, on_wait=on_wait)

    def once() -> bytes:
        if preset in ("openai", "openai_compatible"):
            return _openai_bytes(cfg, prompt, refs)
        raise RuntimeError("Unknown image preset %s" % preset)

    return _run_timed(once, timeout)
