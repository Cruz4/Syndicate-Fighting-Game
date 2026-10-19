"""Sprite Studio backend for Syndicate Fighting Game."""
from __future__ import annotations

import json
import mimetypes
import re
import sys
import traceback
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, unquote, urlparse

HERE = Path(__file__).resolve().parent
WEB = HERE / "web"
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

from backend import (  # noqa: E402
    authorized,
    bind_host,
    bind_port,
    cors_headers,
    ensure_token,
    has_password,
    is_local_client,
    lan_ip,
    password_matches,
    public_urls,
    set_password,
)
from catalog import ROOT, build_catalog, build_fighter, live_status, load_session, save_session  # noqa: E402
from audio import (  # noqa: E402
    assign_voice,
    clear_sound,
    preview_wav,
    resolve_sound_file,
    resolve_voice_file,
    set_mix,
    write_source,
)
from engine import (  # noqa: E402
    add_frames,
    apply_hue,
    apply_move,
    apply_rotate,
    apply_scale,
    clip_payload,
    create_character,
    create_clip,
    export_session_zip,
    import_session_zip,
    delete_frames,
    get_portrait,
    portrait_file,
    roster_thumb_bytes,
    push_clip,
    push_fighter,
    reorder_frames,
    resolve_cel_path,
    revert_clip,
    route_filename,
    save_palettes,
    save_portrait,
    set_ticks,
    smart_ticks,
    uniqueness_report,
    update_clip_meta,
)


def _json(handler: BaseHTTPRequestHandler, code: int, payload) -> None:
    body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    handler.send_response(code)
    handler.send_header("Content-Type", "application/json; charset=utf-8")
    handler.send_header("Cache-Control", "no-store")
    cors_headers(handler)
    handler.send_header("Content-Length", str(len(body)))
    handler.end_headers()
    handler.wfile.write(body)


def _bytes(handler: BaseHTTPRequestHandler, code: int, data: bytes, mime: str, cache=False) -> None:
    handler.send_response(code)
    handler.send_header("Content-Type", mime)
    handler.send_header("Cache-Control", "no-store" if not cache else "public, max-age=30")
    cors_headers(handler)
    handler.send_header("Content-Length", str(len(data)))
    handler.end_headers()
    handler.wfile.write(data)


def parse_multipart(body: bytes, content_type: str) -> tuple[dict, list]:
    m = re.search(r"boundary=([^;]+)", content_type)
    if not m:
        return {}, []
    boundary = m.group(1).strip().strip('"').encode()
    fields: dict = {}
    files: list = []
    for part in body.split(b"--" + boundary):
        if not part or part in (b"--", b"--\r\n", b"\r\n") or part.startswith(b"--"):
            continue
        header, sep, data = part.partition(b"\r\n\r\n")
        if not sep:
            continue
        data = data.rstrip(b"\r\n")
        disp = header.decode("utf-8", "ignore")
        name_m = re.search(r'name="([^"]+)"', disp)
        file_m = re.search(r'filename="([^"]*)"', disp)
        if not name_m:
            continue
        name = name_m.group(1)
        if file_m and file_m.group(1):
            files.append((name, file_m.group(1), data))
        else:
            fields[name] = data.decode("utf-8", "ignore")
    return fields, files


class Handler(BaseHTTPRequestHandler):
    server_version = "SyndicateSpriteStudio/1.0"

    def log_message(self, fmt, *args):
        sys.stderr.write("%s - %s\n" % (self.address_string(), fmt % args))

    def do_OPTIONS(self):
        self.send_response(204)
        cors_headers(self)
        self.end_headers()

    def _gate(self, path: str, method: str) -> bool:
        if authorized(self, path, method):
            return False
        _json(self, 401, {"error": "Sprite Studio token required.", "need_token": True})
        return True

    def do_GET(self):
        try:
            self._get()
        except Exception as e:
            traceback.print_exc()
            _json(self, 500, {"error": str(e)})

    def do_POST(self):
        try:
            self._post()
        except Exception as e:
            traceback.print_exc()
            _json(self, 500, {"error": str(e)})

    def _get(self):
        u = urlparse(self.path)
        path = unquote(u.path)
        q = parse_qs(u.query)
        if self._gate(path, "GET"):
            return

        if path == "/api/status":
            token = ensure_token()
            port = self.server.server_port
            live = live_status()
            phone = public_urls(port, with_token=False)
            payload = {
                "ok": True,
                "name": "Syndicate Sprite Studio",
                "game": "Syndicate Fighting Game",
                "root": str(ROOT),
                "port": port,
                "lan": lan_ip(),
                "gen": live["gen"],
                "at": live["at"],
                "fighters": live["fighters"],
                "local": is_local_client(self),
                "has_password": has_password(),
                "urls": phone,
                "phone_url": next((item for item in phone if "127.0.0.1" not in item), phone[0]),
            }
            if is_local_client(self):
                payload["token"] = token
            return _json(self, 200, payload)

        if path in ("/", "/index.html"):
            return self._static(WEB / "index.html")
        if path.startswith("/static/"):
            return self._static(WEB / path[len("/static/"):])
        if path in ("/app.js", "/styles.css"):
            return self._static(WEB / path.lstrip("/"))

        if path == "/api/catalog":
            return _json(self, 200, build_catalog())

        if path == "/api/session":
            return _json(self, 200, load_session())

        if path == "/api/session/export":
            data = export_session_zip()
            self.send_response(200)
            self.send_header("Content-Type", "application/zip")
            self.send_header("Content-Disposition", 'attachment; filename="sprite-studio-session.zip"')
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
            return

        m = re.fullmatch(r"/api/fighter/([A-Za-z0-9_\-]+)", path)
        if m:
            return _json(self, 200, build_fighter(m.group(1)))

        m = re.fullmatch(r"/api/clip/([A-Za-z0-9_\-]+)/([A-Za-z0-9_\-]+)", path)
        if m:
            kind = q.get("kind", ["clip"])[0]
            return _json(self, 200, clip_payload(m.group(1), m.group(2), kind))

        m = re.fullmatch(r"/api/unique/([A-Za-z0-9_\-]+)", path)
        if m:
            return _json(self, 200, {"dups": uniqueness_report(m.group(1))})

        m = re.fullmatch(r"/api/portrait/([A-Za-z0-9_\-]+)", path)
        if m:
            return _json(self, 200, get_portrait(m.group(1)))

        m = re.fullmatch(r"/portrait/([A-Za-z0-9_\-]+)", path)
        if m:
            if q.get("thumb", ["0"])[0] in ("1", "true", "yes"):
                data = roster_thumb_bytes(m.group(1))
                if not data:
                    self.send_error(404, "portrait not found")
                    return
                return _bytes(self, 200, data, "image/png", cache=False)
            p = portrait_file(m.group(1))
            if p is None:
                self.send_error(404, "portrait not found")
                return
            return _bytes(self, 200, p.read_bytes(), "image/png", cache=False)

        m = re.fullmatch(r"/cel/([A-Za-z0-9_\-]+)/([A-Za-z0-9_\-]+)/(\d+)", path)
        if m:
            kind = q.get("kind", ["clip"])[0]
            src = q.get("src", ["auto"])[0]
            p = resolve_cel_path(m.group(1), m.group(2), int(m.group(3)), kind, src)
            if p is None or not p.is_file():
                self.send_error(404, "cel not found")
                return
            data = p.read_bytes()
            return _bytes(self, 200, data, "image/png", cache=False)

        m = re.fullmatch(r"/sound/([A-Za-z0-9_\-]+)/([A-Za-z0-9_\-]+)/(source|mix)\.wav", path)
        if m:
            p = resolve_sound_file(m.group(1), m.group(2), m.group(3))
            if p is None:
                self.send_error(404, "sound not found")
                return
            return _bytes(self, 200, p.read_bytes(), "audio/wav", cache=False)

        m = re.fullmatch(r"/voice/([A-Za-z0-9_\-]+)/([A-Za-z0-9_\-\.]+)", path)
        if m:
            p = resolve_voice_file(m.group(1), m.group(2))
            if p is None:
                self.send_error(404, "voice not found")
                return
            return _bytes(self, 200, p.read_bytes(), "audio/wav", cache=False)

        self.send_error(404, "not found")

    def _post(self):
        u = urlparse(self.path)
        path = unquote(u.path)
        if self._gate(path, "POST"):
            return
        length = int(self.headers.get("Content-Length", 0) or 0)
        body = self.rfile.read(length) if length else b""
        ctype = self.headers.get("Content-Type", "")

        if path == "/api/login":
            payload = json.loads(body.decode("utf-8") or "{}") if body else {}
            if not has_password():
                return _json(self, 403, {"error": "Set a studio password in the game first (Title → Sprite Studio).", "need_token": True})
            if not password_matches(str(payload.get("password") or "")):
                return _json(self, 401, {"error": "Wrong studio password.", "need_token": True})
            token = ensure_token()
            port = self.server.server_port
            return _json(self, 200, {"ok": True, "token": token, "port": port, "lan": lan_ip(), "phone_url": public_urls(port, with_token=False)[-1]})

        if path == "/api/password":
            payload = json.loads(body.decode("utf-8") or "{}") if body else {}
            try:
                set_password(str(payload.get("password") or ""), str(payload.get("old") or ""))
            except ValueError as e:
                return _json(self, 400, {"error": str(e)})
            return _json(self, 200, {"ok": True, "has_password": True})

        if path == "/api/session/import":
            fields, files = parse_multipart(body, ctype)
            blob = b""
            for _name, _fname, data in files:
                if data:
                    blob = data
                    break
            if not blob:
                return _json(self, 400, {"error": "Drop a session zip to import."})
            sess = import_session_zip(blob)
            return _json(self, 200, {"ok": True, "session": sess, "catalog": build_catalog()})

        if path == "/api/sound/upload":
            fields, files = parse_multipart(body, ctype)
            blob = b""
            fname = "upload.wav"
            for _name, name, data in files:
                if data:
                    blob = data
                    fname = name or fname
                    break
            if not blob:
                return _json(self, 400, {"error": "Drop a WAV (or let the studio convert the file first)."})
            info = write_source(fields.get("fighter", ""), fields.get("clip", ""), blob, fname)
            data = clip_payload(fields["fighter"], fields["clip"], fields.get("kind", "clip"))
            data["sound"] = info
            return _json(self, 200, data)

        if path == "/api/upload":
            fields, files = parse_multipart(body, ctype)
            fid = fields.get("fighter", "")
            current = fields.get("clip", "")
            kind = fields.get("kind", "clip")
            mode = fields.get("mode", "append")
            index = int(fields["index"]) if fields.get("index") not in (None, "") else None
            smart = fields.get("smart", "1") != "0"
            fighter = build_fighter(fid)
            clip_ids = [s["id"] for g in fighter["groups"] for s in g["slots"]]
            grouped: dict[str, list] = {}
            for _field, name, data in files:
                if not data:
                    continue
                target = route_filename(name, clip_ids, current) if smart else current
                grouped.setdefault(target, []).append((name, data))
            results = []
            for clip, imgs in grouped.items():
                dest_kind = kind
                for g in fighter["groups"]:
                    for s in g["slots"]:
                        if s["id"] == clip:
                            dest_kind = s.get("kind", kind)
                add_frames(fid, clip, imgs, dest_kind, mode if clip == current else "append", index if clip == current else None)
                results.append({"clip": clip, "added": len(imgs), "kind": dest_kind})
            return _json(self, 200, {"ok": True, "targets": results})

        payload = json.loads(body.decode("utf-8") or "{}") if body else {}

        if path == "/api/session":
            return _json(self, 200, save_session(payload))

        if path == "/api/reorder":
            reorder_frames(payload["fighter"], payload["clip"], payload["order"], payload.get("kind", "clip"))
            return _json(self, 200, clip_payload(payload["fighter"], payload["clip"], payload.get("kind", "clip")))

        if path == "/api/ticks":
            set_ticks(payload["fighter"], payload["clip"], payload["ticks"], payload.get("kind", "clip"))
            return _json(self, 200, clip_payload(payload["fighter"], payload["clip"], payload.get("kind", "clip")))

        if path == "/api/smart-ticks":
            data = clip_payload(payload["fighter"], payload["clip"], payload.get("kind", "clip"))
            ticks = smart_ticks(
                len(data["frames"]),
                data["slot"].get("startup"),
                data["slot"].get("active"),
                data["slot"].get("recovery"),
                data.get("loop"),
                data["slot"].get("class", "quick"),
            )
            set_ticks(payload["fighter"], payload["clip"], ticks, payload.get("kind", "clip"))
            return _json(self, 200, clip_payload(payload["fighter"], payload["clip"], payload.get("kind", "clip")))

        if path == "/api/sound/fx":
            data = clip_payload(payload["fighter"], payload["clip"], payload.get("kind", "clip"))
            info = set_mix(payload["fighter"], payload["clip"], payload.get("fx") or {}, data.get("slot"), payload.get("key") or "")
            data["sound"] = info
            return _json(self, 200, data)

        if path == "/api/sound/assign":
            info = assign_voice(payload["fighter"], payload["clip"], payload.get("key") or "")
            data = clip_payload(payload["fighter"], payload["clip"], payload.get("kind", "clip"))
            data["sound"] = info
            return _json(self, 200, data)

        if path == "/api/sound/clear":
            info = clear_sound(payload["fighter"], payload["clip"])
            data = clip_payload(payload["fighter"], payload["clip"], payload.get("kind", "clip"))
            data["sound"] = info
            return _json(self, 200, data)

        if path == "/api/sound/preview":
            data = clip_payload(payload["fighter"], payload["clip"], payload.get("kind", "clip"))
            wav = preview_wav(payload["fighter"], payload["clip"], payload.get("fx"), data.get("slot"), payload.get("key") or "")
            return _bytes(self, 200, wav, "audio/wav")

        if path == "/api/clip-meta":
            update_clip_meta(payload["fighter"], payload["clip"], payload, payload.get("kind", "clip"))
            return _json(self, 200, clip_payload(payload["fighter"], payload["clip"], payload.get("kind", "clip")))

        if path == "/api/delete-frames":
            delete_frames(payload["fighter"], payload["clip"], payload.get("ids") or [], payload.get("kind", "clip"))
            return _json(self, 200, clip_payload(payload["fighter"], payload["clip"], payload.get("kind", "clip")))

        if path == "/api/hue":
            scope = payload.get("scope", "selected")
            settings = payload.get("settings") or {}
            fid = payload["fighter"]
            kind = payload.get("kind", "clip")
            ids = payload.get("ids")
            if scope == "fighter":
                fighter = build_fighter(fid)
                for g in fighter["groups"]:
                    for s in g["slots"]:
                        if s["filled"] or s["draft"]:
                            apply_hue(fid, s["id"], None, settings, s.get("kind", "clip"), commit=False)
                push_fighter(fid)
                return _json(self, 200, {"ok": True})
            apply_hue(fid, payload["clip"], None if scope == "clip" else ids, settings, kind)
            return _json(self, 200, clip_payload(fid, payload["clip"], kind))

        if path == "/api/scale":
            scope = payload.get("scope", "selected")
            fid = payload["fighter"]
            kind = payload.get("kind", "clip")
            ids = payload.get("ids")
            factor = float(payload.get("factor", 1))
            if scope == "clip":
                ids = None
            apply_scale(fid, payload["clip"], ids, factor, kind)
            return _json(self, 200, clip_payload(fid, payload["clip"], kind))

        if path == "/api/rotate":
            scope = payload.get("scope", "selected")
            fid = payload["fighter"]
            kind = payload.get("kind", "clip")
            ids = payload.get("ids")
            degrees = float(payload.get("degrees", 0))
            if scope == "clip":
                ids = None
            apply_rotate(fid, payload["clip"], ids, degrees, kind)
            return _json(self, 200, clip_payload(fid, payload["clip"], kind))

        if path == "/api/move":
            scope = payload.get("scope", "selected")
            fid = payload["fighter"]
            kind = payload.get("kind", "clip")
            ids = payload.get("ids")
            if scope == "clip":
                ids = None
            apply_move(fid, payload["clip"], ids, float(payload.get("x", 0)), float(payload.get("y", 0)), kind)
            return _json(self, 200, clip_payload(fid, payload["clip"], kind))

        if path == "/api/palettes":
            fid = payload["fighter"]
            pals = save_palettes(fid, payload.get("palettes") or [], bool(payload.get("push", True)))
            fighter = build_fighter(fid)
            return _json(self, 200, {"ok": True, "palettes": pals, "fighter": fighter})

        if path == "/api/revert":
            revert_clip(payload["fighter"], payload["clip"], payload.get("kind", "clip"))
            return _json(self, 200, clip_payload(payload["fighter"], payload["clip"], payload.get("kind", "clip")))

        if path == "/api/push":
            if payload.get("all"):
                return _json(self, 200, push_fighter(payload["fighter"]))
            return _json(self, 200, push_clip(payload["fighter"], payload["clip"], payload.get("kind", "clip")))

        if path == "/api/create-character":
            return _json(self, 200, create_character(payload))

        if path == "/api/portrait":
            import base64
            png_b64 = payload.get("png") or ""
            if "," in png_b64:
                png_b64 = png_b64.split(",", 1)[1]
            png = base64.b64decode(png_b64)
            return _json(self, 200, save_portrait(
                payload["fighter"],
                {
                    "x": payload.get("x"),
                    "y": payload.get("y"),
                    "s": payload.get("s"),
                    "clip": payload.get("clip"),
                    "cel": payload.get("cel"),
                },
                png,
                bool(payload.get("push", True)),
            ))

        if path == "/api/create-clip":
            created = create_clip(payload["fighter"], payload)
            return _json(self, 200, {"fighter": build_fighter(payload["fighter"]), "clip": created.get("id") or payload.get("id")})

        self.send_error(404, "not found")

    def _static(self, path: Path):
        path = path.resolve()
        if WEB not in path.parents and path.parent != WEB:
            self.send_error(403)
            return
        if not path.is_file():
            self.send_error(404)
            return
        mime = mimetypes.guess_type(str(path))[0] or "application/octet-stream"
        _bytes(self, 200, path.read_bytes(), mime)


def main():
    host = bind_host()
    wanted = bind_port()
    httpd = None
    port = wanted
    for candidate in range(wanted, wanted + 10):
        try:
            httpd = ThreadingHTTPServer((host, candidate), Handler)
            port = candidate
            break
        except OSError:
            continue
    if httpd is None:
        raise SystemExit(f"Could not bind Sprite Studio on {host}:{wanted}-{wanted + 9}")
    token = ensure_token()
    local_urls = public_urls(port, token, with_token=True)
    phone_urls = public_urls(port, with_token=False)
    print("Syndicate Sprite Studio  (backend for Syndicate Fighting Game)")
    print(f"  files: {ROOT}")
    print(f"  this PC: {local_urls[0]}")
    phone = next((item for item in phone_urls if "127.0.0.1" not in item), phone_urls[0])
    print(f"  phone / Android (same wifi): {phone}")
    print("  Phone login: the password from the game (Title -> Sprite Studio).")
    print("  Push clip / Push fighter writes into game/assets and game/data/fighters.")
    print("  Leave this window open. A running Godot fight reloads those files.")
    print("  If a phone cannot open the page, allow Python through Windows Firewall.")
    try:
        webbrowser.open(local_urls[0])
    except Exception:
        pass
    httpd.serve_forever()


if __name__ == "__main__":
    main()
