"""Local image server for Forge (SDXL Turbo). No OpenAI image charges.

Install once:
  tools\\.venv\\Scripts\\pip install -r tools/forge/requirements-local.txt

On NVIDIA GPUs (much faster previews), install CUDA torch once:
  tools\\.venv\\Scripts\\pip install --force-reinstall torch --index-url https://download.pytorch.org/whl/cu124

Run:
  tools\\.venv\\Scripts\\python.exe tools/forge/local_sd_server.py --port 8767 --preload --fast

Point Forge at it with tools/forge/config.local.json (see config.local.json.example).
"""
from __future__ import annotations

import argparse
import base64
import io
import json
import os
import socket
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from PIL import Image

_txt_pipe = None
_img_pipe = None
_lora_path = ""
_pipe_lock = threading.Lock()
_gen_slot = threading.Lock()
_device = "cpu"
_fast_cuda = True
_prog_lock = threading.Lock()
_prog = {
    "busy": False,
    "step": 0,
    "steps": 1,
    "started": 0.0,
    "last_sec": 0.0,
    "samples": [],
    "loading": False,
}


def _dtype():
    import torch

    return torch.float16 if _device == "cuda" else torch.float32


def _tune_pipe(pipe) -> None:
    if _device != "cuda":
        return
    try:
        pipe.enable_xformers_memory_efficient_attention()
    except Exception:
        pass
    # 12 GB cards page to system RAM if we skip this; paging is what froze the PC.
    try:
        pipe.enable_attention_slicing()
    except Exception:
        pass
    try:
        pipe.enable_vae_slicing()
    except Exception:
        pass
    # Decoding a 768+ picture in one VAE pass is the peak-VRAM moment; with the game, Cursor and a
    # browser holding 3-4 GB of the same card, that peak is what hung the GPU. Tiles keep it small.
    try:
        pipe.enable_vae_tiling()
    except Exception:
        pass


def _set_loading(flag: bool) -> None:
    with _prog_lock:
        _prog["loading"] = bool(flag)


def _ensure_txt():
    global _txt_pipe, _device
    import torch
    from diffusers import AutoPipelineForText2Image

    if _txt_pipe is not None:
        return
    _set_loading(True)
    try:
        _device = "cuda" if torch.cuda.is_available() else "cpu"
        if _device == "cuda":
            torch.backends.cuda.matmul.allow_tf32 = True
            torch.backends.cudnn.allow_tf32 = True
        kw = {"torch_dtype": _dtype(), "variant": "fp16" if _device == "cuda" else None}
        pipe = AutoPipelineForText2Image.from_pretrained("stabilityai/sdxl-turbo", **kw)
        pipe.to(_device)
        _tune_pipe(pipe)
        _txt_pipe = pipe
    finally:
        _set_loading(False)


def _ensure_img():
    global _img_pipe
    from diffusers import AutoPipelineForImage2Image

    if _img_pipe is not None:
        return
    _ensure_txt()
    _set_loading(True)
    try:
        # Share the UNet, VAE and text encoders with the text2img pipe. A second full copy
        # of SDXL does not fit a 12 GB card: it paged to system RAM and every step took 20 s+.
        pipe = AutoPipelineForImage2Image.from_pipe(_txt_pipe)
        _tune_pipe(pipe)
        _img_pipe = pipe
    finally:
        _set_loading(False)


_NEGATIVE = (
    "photorealistic, 3d render, blurry, soft focus, depth of field, gradient background, "
    "checkerboard, watermark, text, logo, multiple people, extra limbs, deformed hands, "
    "grey backdrop, white backdrop, white oval, paper background, gray halo, haze, noise, "
    "generic human bodybuilder, tank top, werewolf man"
)


def _snap_dim(n: int) -> int:
    n = max(512, min(1536, int(n)))
    return (n // 8) * 8


def _mark_step(step: int) -> None:
    with _prog_lock:
        _prog["step"] = max(0, int(step))


def _step_cb(pipe, step, timestep, kw):
    _mark_step(int(step) + 1)
    return kw


def progress_snapshot() -> dict:
    with _prog_lock:
        busy = bool(_prog["busy"]) or _gen_slot.locked()
        step = int(_prog["step"] or 0)
        steps = max(1, int(_prog["steps"] or 1))
        started = float(_prog["started"] or 0.0)
        samples = list(_prog["samples"] or [])
        last = float(_prog["last_sec"] or 0.0)
        loading = bool(_prog.get("loading"))
    elapsed = (time.perf_counter() - started) if busy and started else 0.0
    avg = (sum(samples[-8:]) / float(len(samples[-8:]))) if samples else (last or 6.0)
    if busy:
        frac = min(0.98, step / float(steps)) if step > 0 else min(0.9, elapsed / max(avg, 0.4))
        eta = max(0.0, avg - elapsed)
        pct = 100.0 * frac
    else:
        frac = 0.0
        eta = 0.0
        pct = 0.0
    return {
        "busy": busy,
        "loading": loading,
        "step": step,
        "steps": steps,
        "elapsed_sec": round(elapsed, 2),
        "eta_sec": round(eta, 1),
        "pct": round(pct, 1),
        "last_sec": round(avg, 2),
        "avg_sec": round(avg, 2),
    }


def _composite_pose(ref: Image.Image, pose_b64: str, width: int, height: int) -> Image.Image:
    if not pose_b64:
        return ref
    pose = Image.open(io.BytesIO(base64.b64decode(pose_b64))).convert("RGBA").resize((width, height))
    # Full-strength stick figures survive a 2-3 step denoise as cyan lines in the finished cel.
    # Faint ones still steer the pose without being drawn.
    alpha = pose.getchannel("A").point(lambda a: int(a * 0.28))
    pose.putalpha(alpha)
    base = ref.convert("RGBA")
    base.alpha_composite(pose)
    return base.convert("RGB")


def _unload() -> None:
    """Drop the Turbo pipes so a LoRA train can use the 12 GB card."""
    global _txt_pipe, _img_pipe, _lora_path
    with _pipe_lock:
        _txt_pipe = None
        _img_pipe = None
        _lora_path = ""
    try:
        import gc
        import torch

        gc.collect()
        if torch.cuda.is_available():
            torch.cuda.empty_cache()
        print("Unloaded SDXL pipes.", flush=True)
    except Exception as exc:
        print("Unload: %s" % exc, flush=True)


def _apply_lora(pipe, lora_path: str, scale: float) -> None:
    global _lora_path
    path = str(lora_path or "").strip()
    if not path or not os.path.isfile(path):
        return
    with _pipe_lock:
        if _lora_path != path:
            try:
                if _lora_path:
                    pipe.unload_lora_weights()
            except Exception:
                pass
            pipe.load_lora_weights(path)
            _lora_path = path
        try:
            pipe.set_adapters(["default"], adapter_weights=[float(scale)])
        except Exception:
            try:
                pipe.fuse_lora(lora_scale=float(scale))
            except Exception:
                pass


def _generate(
    prompt: str,
    ref_b64: str,
    width: int = 1024,
    height: int = 1024,
    steps: int = 6,
    pose_b64: str = "",
    lora_path: str = "",
    lora_scale: float = 0.75,
) -> bytes:
    width = _snap_dim(width)
    height = _snap_dim(height)
    steps = max(1, min(8, int(steps)))
    t0 = time.perf_counter()
    with _prog_lock:
        _prog["busy"] = True
        _prog["step"] = 0
        _prog["steps"] = steps
        _prog["started"] = t0
    try:
        with _pipe_lock:
            full = prompt.strip()
            if "one character" not in full.lower():
                full += (
                    ". Single fighting-game character, one pose only, side view facing right, "
                    "sharp cel shading, solid flat magenta background, no pose sheet."
                )
            common = {
                "prompt": full,
                "negative_prompt": _NEGATIVE,
                "num_inference_steps": steps,
                "guidance_scale": 0.0,
            }
            try:
                common["callback_on_step_end"] = _step_cb
            except Exception:
                pass
            if ref_b64:
                _ensure_img()
                with _prog_lock:
                    _prog["started"] = time.perf_counter()  # loading time is not drawing time
                if lora_path:
                    _apply_lora(_img_pipe, lora_path, lora_scale)
                ref = Image.open(io.BytesIO(base64.b64decode(ref_b64))).convert("RGB").resize((width, height))
                ref = _composite_pose(ref, pose_b64, width, height)
                strength = 0.58 if pose_b64 else 0.52
                try:
                    out = _img_pipe(image=ref, strength=strength, **common)
                except TypeError:
                    common.pop("callback_on_step_end", None)
                    out = _img_pipe(image=ref, strength=strength, **common)
            else:
                _ensure_txt()
                with _prog_lock:
                    _prog["started"] = time.perf_counter()
                if lora_path:
                    _apply_lora(_txt_pipe, lora_path, lora_scale)
                try:
                    out = _txt_pipe(width=width, height=height, **common)
                except TypeError:
                    common.pop("callback_on_step_end", None)
                    out = _txt_pipe(width=width, height=height, **common)
        image = out.images[0].convert("RGBA")
        buf = io.BytesIO()
        image.save(buf, format="PNG")
        elapsed = time.perf_counter() - t0
        with _prog_lock:
            _prog["last_sec"] = elapsed
            samples = list(_prog["samples"] or [])
            samples.append(elapsed)
            _prog["samples"] = samples[-12:]
            _prog["step"] = steps
        print(
            "generate %dx%d steps=%d device=%s %.1fs" % (width, height, steps, _device, elapsed),
            flush=True,
        )
        return buf.getvalue()
    finally:
        with _prog_lock:
            _prog["busy"] = False
            _prog["started"] = 0.0


def _warmup() -> None:
    """Compile CUDA once. Skip if VRAM is already tight."""
    try:
        import torch

        if torch.cuda.is_available():
            free, total = torch.cuda.mem_get_info()
            if total and free / total < 0.25:
                print("Warmup skipped (GPU already full).", flush=True)
                return
        _generate("side view fighting game character silhouette", "", 512, 512, steps=1)
        print("Warmup done.", flush=True)
    except Exception as exc:
        print("Warmup skipped: %s" % exc, flush=True)


def _port_held(port: int) -> bool:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.settimeout(0.3)
        return s.connect_ex(("127.0.0.1", port)) == 0


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt: str, *args) -> None:
        print("%s - %s" % (self.address_string(), fmt % args))

    def do_GET(self) -> None:
        path = self.path.rstrip("/")
        if path in ("", "/"):
            body = json.dumps({"ok": True, "hint": "POST /generate with JSON prompt"}).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if path in ("/health", "/progress"):
            ready = _txt_pipe is not None
            payload = {"ok": True, "ready": ready, "device": _device, "lora": _lora_path}
            payload.update(progress_snapshot())
            body = json.dumps(payload).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        self.send_error(404)

    def do_POST(self) -> None:
        path = self.path.rstrip("/")
        if path == "/unload":
            _unload()
            body = json.dumps({"ok": True, "unloaded": True}).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if path != "/generate":
            self.send_error(404)
            return
        n = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(n) if n > 0 else b"{}"
        try:
            data = json.loads(raw.decode("utf-8"))
        except json.JSONDecodeError:
            self.send_error(400, "bad json")
            return
        prompt = str(data.get("prompt") or "").strip()
        if not prompt:
            self.send_error(400, "prompt required")
            return
        if _txt_pipe is None:
            msg = json.dumps({"error": "model still loading; retry in a few seconds"}).encode("utf-8")
            self.send_response(503)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(msg)))
            self.end_headers()
            self.wfile.write(msg)
            return
        ref = str(data.get("reference_b64") or "")
        width = int(data.get("width") or 1024)
        height = int(data.get("height") or 1024)
        steps = int(data.get("steps") or 6)
        pose_b64 = str(data.get("pose_b64") or "")
        lora_path = str(data.get("lora_path") or "")
        lora_scale = float(data.get("lora_scale") or 0.75)
        if not _gen_slot.acquire(blocking=False):
            msg = json.dumps({"error": "GPU is still drawing the previous picture; retry in a few seconds"}).encode(
                "utf-8"
            )
            self.send_response(503)
            self.send_header("Content-Type", "application/json")
            self.send_header("Retry-After", "5")
            self.send_header("Content-Length", str(len(msg)))
            self.end_headers()
            self.wfile.write(msg)
            return
        png = b""
        try:
            png = _generate(
                prompt,
                ref,
                width,
                height,
                steps=steps,
                pose_b64=pose_b64,
                lora_path=lora_path,
                lora_scale=lora_scale,
            )
        except Exception as exc:
            msg = json.dumps({"error": str(exc)}).encode("utf-8")
            self.send_response(500)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(msg)))
            self.end_headers()
            self.wfile.write(msg)
            return
        finally:
            _gen_slot.release()
        self.send_response(200)
        self.send_header("Content-Type", "image/png")
        self.send_header("Content-Length", str(len(png)))
        self.end_headers()
        self.wfile.write(png)


def _preload_async(warm: bool) -> None:
    print("Loading SDXL Turbo (text2img first; img2img loads when clips need it)…", flush=True)
    try:
        _ensure_txt()
        print("Ready on %s" % _device, flush=True)
        if warm:
            _warmup()
    except Exception as exc:
        print("SDXL load failed: %s" % exc, flush=True)


def _wedge_watch() -> None:
    """A picture that never reaches step 1 is wedged. Exit so a supervisor can load a fresh GPU."""
    while True:
        time.sleep(5)
        snap = progress_snapshot()
        if snap.get("loading"):
            continue  # weights are still coming off the disk; that is not a wedge
        elapsed = float(snap.get("elapsed_sec") or 0)
        step = int(snap.get("step") or 0)
        # A healthy 2-step 768 picture takes ~4 s; a 6-step 1536 sheet under a minute. A picture
        # that has not finished after this long is a hung CUDA kernel (VRAM paged to system RAM),
        # and the only way back is a fresh process.
        if snap.get("busy") and ((step <= 0 and elapsed >= 150) or elapsed >= 240):
            print(
                "WEDGE: a picture sat on the GPU for %.0fs (step %d). Closing this server so the supervisor reloads it."
                % (elapsed, step),
                flush=True,
            )
            os._exit(3)


def main() -> None:
    global _fast_cuda
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8767)
    parser.add_argument("--preload", action="store_true", help="Load SDXL Turbo at startup (slow first launch).")
    parser.add_argument(
        "--fast",
        action="store_true",
        default=True,
        help="Prefer speed on CUDA (default on). Use --no-fast for lower VRAM.",
    )
    parser.add_argument("--no-fast", action="store_false", dest="fast")
    parser.add_argument("--warmup", action="store_true", default=True, help="One tiny gen after load (default on).")
    parser.add_argument("--no-warmup", action="store_false", dest="warmup")
    args = parser.parse_args()
    _fast_cuda = bool(args.fast)
    if _port_held(args.port):
        print(
            "Port %d is already serving. Not loading another SDXL copy (that is what froze the GPU)."
            % args.port,
            flush=True,
        )
        sys.exit(0)
    ThreadingHTTPServer.allow_reuse_address = False
    try:
        server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    except OSError as exc:
        print("Could not bind 127.0.0.1:%d (%s). Leaving." % (args.port, exc), flush=True)
        sys.exit(1)
    print("Local image server on http://127.0.0.1:%d/generate" % args.port, flush=True)
    print("One copy only. Close this window to free the GPU.", flush=True)
    threading.Thread(target=_wedge_watch, name="sdxl-wedge-watch", daemon=True).start()
    if args.preload:
        threading.Thread(
            target=_preload_async, args=(args.warmup,), name="sdxl-preload", daemon=True
        ).start()
    server.serve_forever()


if __name__ == "__main__":
    main()
