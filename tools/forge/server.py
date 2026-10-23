"""Local character factory. Binds to 127.0.0.1. The game never sees the API key."""
from __future__ import annotations

import argparse
import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import commission  # noqa: E402
import local_probe  # noqa: E402
import policy  # noqa: E402
import resources  # noqa: E402
from worker import Factory  # noqa: E402

FACTORY: Factory | None = None

_CLIENT_GONE = (ConnectionAbortedError, ConnectionResetError, BrokenPipeError, TimeoutError)


class _QuietServer(ThreadingHTTPServer):
    """Godot cancels in-flight polls. That is not a factory crash."""

    daemon_threads = True

    def handle_error(self, request, client_address):
        exc = sys.exc_info()[1]
        if isinstance(exc, _CLIENT_GONE):
            return
        if isinstance(exc, OSError) and getattr(exc, "winerror", None) in (10053, 10054, 10058):
            return
        super().handle_error(request, client_address)


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt: str, *args) -> None:
        if FACTORY:
            FACTORY.log(fmt % args)

    def _json(self, code: int, payload: dict) -> None:
        raw = json.dumps(payload).encode("utf-8")
        try:
            self.send_response(code)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)
        except (ConnectionAbortedError, ConnectionResetError, BrokenPipeError, TimeoutError, OSError):
            return

    def _body(self) -> dict:
        n = int(self.headers.get("Content-Length") or 0)
        if n <= 0:
            return {}
        raw = self.rfile.read(n)
        try:
            data = json.loads(raw.decode("utf-8"))
        except json.JSONDecodeError:
            return {}
        return data if isinstance(data, dict) else {}

    def _job_id(self, path: str) -> str:
        parts = [p for p in path.split("/") if p]
        # /api/character-jobs/{id}/...
        if len(parts) >= 3 and parts[0] == "api" and parts[1] == "character-jobs":
            return parts[2]
        return ""

    def _commission_id(self, path: str) -> str:
        parts = [p for p in path.split("/") if p]
        if len(parts) >= 3 and parts[0] == "api" and parts[1] == "commission":
            return parts[2]
        return ""

    def _commission_post(self, path: str, body: dict) -> None:
        job_id = self._commission_id(path)
        storage = FACTORY.storage
        if path.endswith("/brief"):
            payload = commission.update_brief(storage, job_id, body)
        elif path.endswith("/name"):
            payload = commission.rename(storage, job_id, str(body.get("display_name") or ""))
        elif path.endswith("/ingest"):
            paths = body.get("paths") or []
            if not isinstance(paths, list):
                raise ValueError("Choose a file first.")
            payload = commission.ingest(storage, job_id, [str(p) for p in paths], str(body.get("kind") or ""))
            if FACTORY:
                FACTORY.log("commission %s ingested %s" % (job_id, body.get("kind") or ""))
        elif path.endswith("/seen"):
            payload = commission.mark_seen(storage, job_id, str(body.get("clip") or ""))
        elif path.endswith("/keep"):
            payload = commission.set_kept(storage, job_id, str(body.get("clip") or ""), bool(body.get("keep", True)))
        elif path.endswith("/commit-kept"):
            payload = commission.commit_kept(storage, job_id)
        elif path.endswith("/commit"):
            clips = body.get("clips") or []
            if not isinstance(clips, list):
                raise ValueError("Pick a move to add.")
            payload = commission.commit_clips(storage, job_id, [str(c) for c in clips])
        else:
            self._json(404, {"error": "Not found."})
            return
        self._json(200, payload)

    def do_GET(self) -> None:
        path = urlparse(self.path).path
        if path == "/api/status":
            cfg = policy.load_config()
            preset = str(cfg.get("preset") or "openai")
            if preset in ("openai", "openai_compatible"):
                image_backend = "openai_cloud"
            elif preset == "http":
                image_backend = "local_http"
            else:
                image_backend = preset
            active = FACTORY.active_job()
            local_url = str((cfg.get("http") or {}).get("url") or "")
            local_sd = local_probe.probe(local_url) if image_backend == "local_http" else None
            payload = {
                "ok": True,
                "preset": preset,
                "image_model": cfg.get("image_model"),
                "image_backend": image_backend,
                "local_image_url": local_url,
                "local_sd": local_sd,
                "director_model": cfg.get("director_model"),
                "director_offline": bool(cfg.get("director_offline")),
                "key_set": policy.key_set(),
                "resources": resources.snapshot(),
                "local_config": (policy.CONFIG_PATH.parent / "config.local.json").is_file(),
            }
            if image_backend == "local_http" and local_sd and not local_sd.get("ok"):
                payload["ok"] = False
                payload["forge_hint"] = local_sd.get("error") or "Start tools\\start_forge_local.bat"
            ctx = FACTORY.queue_context()
            payload["factory_queue"] = [
                {
                    "id": j.get("id"),
                    "display_name": j.get("display_name", ""),
                    "state": j.get("state"),
                    "running": bool(j.get("running")),
                }
                for j in (ctx.get("pending") or [])
            ]
            if active:
                payload["active_job"] = FACTORY.public(active, ctx)
            self._json(200, payload)
            return
        if path == "/api/hud":
            cfg = policy.load_config()
            preset = str(cfg.get("preset") or "openai")
            local_url = str((cfg.get("http") or {}).get("url") or "")
            local_sd = local_probe.probe(local_url) if preset == "http" else None
            watch = (
                "queued",
                "designing",
                "awaiting_design_approval",
                "locking_references",
                "generating_clips",
                "reviewing_clips",
                "repairing",
                "needs_review",
                "failed",
                "ready",
            )
            jobs = [j for j in FACTORY.list_public() if str(j.get("state") or "") in watch]
            self._json(
                200,
                {
                    "ok": True,
                    "jobs": jobs,
                    "sd": local_sd or {},
                    "avg_draw_sec": round(FACTORY._avg_draw(), 2),
                },
            )
            return
        if path == "/api/character-jobs":
            self._json(200, {"jobs": FACTORY.list_public()})
            return
        if path.startswith("/api/character-jobs/"):
            job_id = self._job_id(path)
            try:
                job = FACTORY.load(job_id)
            except Exception:
                self._json(404, {"error": "No such job."})
                return
            self._json(200, FACTORY.public(job, FACTORY.queue_context()))
            return
        if path.startswith("/api/commission/"):
            job_id = self._commission_id(path)
            try:
                self._json(200, commission.get(FACTORY.storage, job_id))
            except ValueError as exc:
                self._json(404, {"error": str(exc)})
            return
        self._json(404, {"error": "Not found."})

    def do_POST(self) -> None:
        path = urlparse(self.path).path.rstrip("/")
        body = self._body()
        try:
            if path == "/api/character-jobs":
                idem = self.headers.get("Idempotency-Key", "")
                job = FACTORY.create(body, idem)
                self._json(200, FACTORY.public(job, FACTORY.queue_context()))
                return
            if path == "/api/commission":
                self._json(200, commission.create(FACTORY.storage, body))
                return
            if path == "/api/commission/drop":
                self._json(200, commission.open_drop(FACTORY.storage, body))
                return
            if path.startswith("/api/commission/"):
                self._commission_post(path, body)
                return
            if path == "/api/character-jobs/cancel-all":
                self._json(200, FACTORY.cancel_all())
                return
            job_id = self._job_id(path)
            if path.endswith("/approve-design"):
                job = FACTORY.approve_design(job_id)
            elif path.endswith("/retry-design"):
                job = FACTORY.retry_design(job_id)
            elif path.endswith("/resolve-review"):
                job = FACTORY.resolve_review(job_id, str(body.get("decision") or ""))
            elif path.endswith("/brief"):
                job = FACTORY.rewrite_brief(job_id, body)
            elif path.endswith("/clip-action"):
                job = FACTORY.rewrite_clip_action(job_id, body)
            elif path.endswith("/redraw-clip"):
                job = FACTORY.redraw_clip(job_id, body)
            elif path.endswith("/resume") or path.endswith("/restart"):
                job = FACTORY.restart(job_id) if path.endswith("/restart") else FACTORY.resume(job_id)
            elif path.endswith("/delete"):
                job = FACTORY.delete_job(job_id)
            elif path.endswith("/cancel"):
                job = FACTORY.cancel(job_id)
            elif path.endswith("/prioritize"):
                job = FACTORY.prioritize(job_id)
            else:
                self._json(404, {"error": "Not found."})
                return
            self._json(200, FACTORY.public(job, FACTORY.queue_context()))
        except ValueError as exc:
            self._json(400, {"error": str(exc)})
        except Exception as exc:
            self._json(500, {"error": str(exc)})


def _say(msg: str) -> None:
    print(msg, flush=True)
    if FACTORY:
        FACTORY.log(msg)


def main() -> None:
    global FACTORY
    parser = argparse.ArgumentParser()
    parser.add_argument("--storage", required=True)
    parser.add_argument("--port", type=int, default=8766)
    args = parser.parse_args()
    print("Loading factory jobs...", flush=True)
    FACTORY = Factory(Path(args.storage))
    cfg = policy.load_config()
    preset = str(cfg.get("preset") or "openai")
    local_file = policy.CONFIG_PATH.parent / "config.local.json"
    _say(
        "Forge is live on 127.0.0.1:%d  preset=%s  storage=%s"
        % (args.port, preset, args.storage)
    )
    if preset == "http":
        _say("images -> %s" % str((cfg.get("http") or {}).get("url") or ""))
    elif preset in ("paused", "off", "stop"):
        _say("Drawing is paused. Jobs will not call fal / Horde until you start a fighter again.")
    elif local_file.is_file():
        _say("Using config.local.json preset=%s" % preset)
    _say("Leave this window open. Closing it stops the factory.")
    try:
        server = _QuietServer(("127.0.0.1", args.port), Handler)
        server.serve_forever()
    except OSError as exc:
        _say("Could not bind 127.0.0.1:%d: %s" % (args.port, exc))
        raise


if __name__ == "__main__":
    main()
