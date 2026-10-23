"""Syndicate play server — one port for the join page, web build, and match relay.

Host from this PC (LAN or a public tunnel) or copy the folder to a VPS.
Arcade / Versus never need this process. Close it to take the play link offline.
Overwrite build/web and restart (or just reload) to push an update.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import re
import shutil
import socket
import struct
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
PID_PATH = HERE / ".play.pid"
WS_MAGIC = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
ROOM_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
MIME = {
    ".html": "text/html; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".mjs": "text/javascript; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".wasm": "application/wasm",
    ".json": "application/json",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".svg": "image/svg+xml",
    ".ico": "image/x-icon",
    ".pck": "application/octet-stream",
    ".gz": "application/gzip",
}

STATE: dict = {
    "port": 8787,
    "bind": "0.0.0.0",
    "public_base": "",
    "public_url": "",
    "web_dir": ROOT / "build" / "web",
    "lobby": HERE / "lobby.html",
    "stop": False,
    "httpd": None,
    "tunnel": None,
}


def lan_ip() -> str:
    try:
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.connect(("8.8.8.8", 80))
        ip = sock.getsockname()[0]
        sock.close()
        if ip and not ip.startswith("127."):
            return ip
    except OSError:
        pass
    return ""


def _cfg_load(path: Path) -> dict:
    if not path.is_file():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}
    return data if isinstance(data, dict) else {}


def http_bases() -> list[str]:
    port = int(STATE["port"])
    out: list[str] = []
    pub = str(STATE.get("public_url") or STATE.get("public_base") or "").rstrip("/")
    if pub:
        out.append(pub)
    ip = lan_ip()
    if ip:
        out.append(f"http://{ip}:{port}")
    out.append(f"http://127.0.0.1:{port}")
    # unique, keep order
    seen: set[str] = set()
    uniq: list[str] = []
    for u in out:
        if u not in seen:
            seen.add(u)
            uniq.append(u)
    return uniq


def join_url(room: str, base: str = "") -> str:
    room = (room or "").strip().upper()
    root = (base or (http_bases()[0] if http_bases() else f"http://127.0.0.1:{STATE['port']}")).rstrip("/")
    return f"{root}/?room={room}"


def ws_accept(key: str) -> str:
    digest = hashlib.sha1((key + WS_MAGIC).encode("utf-8")).digest()
    return base64.b64encode(digest).decode("ascii")


def new_room() -> str:
    raw = os.urandom(8)
    n = int.from_bytes(raw, "big")
    chars = ROOM_CHARS
    out = []
    for _ in range(6):
        out.append(chars[n % len(chars)])
        n //= len(chars)
    code = "".join(out)
    with HUB.lock:
        if code in HUB.rooms:
            return new_room()
    return code


def is_local(handler: BaseHTTPRequestHandler) -> bool:
    host = handler.client_address[0]
    return host in ("127.0.0.1", "::1", "localhost")


def web_dir() -> Path:
    return Path(STATE["web_dir"]).resolve()


def has_web_build() -> bool:
    return (web_dir() / "index.html").is_file()


class Client:
    def __init__(self, sock: socket.socket, room: str, host: bool):
        self.sock = sock
        self.room = room
        self.host = host
        self.lock = threading.Lock()
        self.alive = True

    def send(self, payload: dict) -> None:
        raw = json.dumps(payload, separators=(",", ":")).encode("utf-8")
        frame = encode_frame(raw, opcode=1)
        with self.lock:
            if not self.alive:
                return
            try:
                self.sock.sendall(frame)
            except OSError:
                self.alive = False


class Hub:
    def __init__(self) -> None:
        self.lock = threading.Lock()
        self.rooms: dict[str, list[Client]] = {}

    def join(self, client: Client) -> tuple[Client, list[Client]]:
        with self.lock:
            peers = self.rooms.setdefault(client.room, [])
            if any(p is client for p in peers):
                return client, list(peers)
            if len(peers) >= 2:
                raise ValueError("Room is full")
            if client.host and not any(p.host for p in peers):
                client.host = True
            else:
                client.host = False
            peers.append(client)
            return client, list(peers)

    def leave(self, client: Client) -> list[Client]:
        with self.lock:
            peers = self.rooms.get(client.room, [])
            rest = [p for p in peers if p is not client]
            if rest:
                self.rooms[client.room] = rest
            else:
                self.rooms.pop(client.room, None)
            return rest

    def others(self, client: Client) -> list[Client]:
        with self.lock:
            return [p for p in self.rooms.get(client.room, []) if p is not client]


HUB = Hub()


def encode_frame(payload: bytes, opcode: int = 1) -> bytes:
    header = bytearray()
    header.append(0x80 | (opcode & 0x0F))
    n = len(payload)
    if n < 126:
        header.append(n)
    elif n < 65536:
        header.append(126)
        header.extend(struct.pack("!H", n))
    else:
        header.append(127)
        header.extend(struct.pack("!Q", n))
    return bytes(header) + payload


def recv_exact(sock: socket.socket, n: int) -> bytes:
    buf = b""
    while len(buf) < n:
        chunk = sock.recv(n - len(buf))
        if not chunk:
            raise ConnectionError("closed")
        buf += chunk
    return buf


def decode_frame(sock: socket.socket, idle_sec: float | None = None) -> tuple[int, bytes]:
    sock.settimeout(idle_sec)
    try:
        header = recv_exact(sock, 2)
    except socket.timeout as exc:
        raise TimeoutError("idle") from exc
    finally:
        sock.settimeout(None)
    opcode = header[0] & 0x0F
    masked = (header[1] & 0x80) != 0
    length = header[1] & 0x7F
    if length == 126:
        length = struct.unpack("!H", recv_exact(sock, 2))[0]
    elif length == 127:
        length = struct.unpack("!Q", recv_exact(sock, 8))[0]
    mask = recv_exact(sock, 4) if masked else b""
    payload = recv_exact(sock, length) if length else b""
    if masked:
        payload = bytes(b ^ mask[i % 4] for i, b in enumerate(payload))
    return opcode, payload


def send_raw(sock: socket.socket, payload: bytes, opcode: int = 1) -> None:
    sock.sendall(encode_frame(payload, opcode=opcode))


def status_payload() -> dict:
    bases = http_bases()
    ip = lan_ip()
    port = int(STATE["port"])
    pub = str(STATE.get("public_url") or STATE.get("public_base") or "").rstrip("/")
    local = f"http://127.0.0.1:{port}"
    lan = f"http://{ip}:{port}" if ip else ""
    return {
        "ok": True,
        "port": port,
        "lan": ip,
        "local_url": local + "/",
        "lan_url": (lan + "/") if lan else "",
        "public_url": (pub + "/") if pub else "",
        "join_bases": [b + "/" for b in bases],
        "ws": f"ws://127.0.0.1:{port}/ws",
        "web_build": has_web_build(),
        "rooms": len(HUB.rooms),
        "room_ids": list(HUB.rooms.keys()),
        "tunnel": bool(STATE.get("public_url")),
        "offline": bool(STATE["stop"]),
    }


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt: str, *args) -> None:
        sys.stderr.write("[play] " + (fmt % args) + "\n")

    def _send(self, code: int, body: bytes, content_type: str, extra: list[tuple[str, str]] | None = None) -> None:
        try:
            self.send_response(code)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("Access-Control-Allow-Origin", "*")
            for k, v in extra or []:
                self.send_header(k, v)
            self.end_headers()
            self.wfile.write(body)
        except (ConnectionAbortedError, ConnectionResetError, BrokenPipeError, TimeoutError, OSError):
            return

    def _json(self, code: int, payload: dict) -> None:
        self._send(code, json.dumps(payload).encode("utf-8"), "application/json; charset=utf-8")

    def do_OPTIONS(self) -> None:
        self._send(204, b"", "text/plain", [
            ("Access-Control-Allow-Methods", "GET, POST, DELETE, OPTIONS"),
            ("Access-Control-Allow-Headers", "Content-Type"),
        ])

    def do_DELETE(self) -> None:
        path = urlparse(self.path).path
        if path == "/api/tunnel":
            if not is_local(self):
                self._json(403, {"ok": False, "error": "local only"})
                return
            stop_tunnel()
            self._json(200, status_payload())
            return
        self._json(404, {"ok": False})

    def do_POST(self) -> None:
        path = urlparse(self.path).path
        if path == "/api/stop":
            if not is_local(self):
                self._json(403, {"ok": False, "error": "local only"})
                return
            self._json(200, {"ok": True, "stopping": True})
            threading.Thread(target=shutdown_soon, daemon=True).start()
            return
        if path == "/api/tunnel":
            if not is_local(self):
                self._json(403, {"ok": False, "error": "local only"})
                return
            err = start_tunnel()
            payload = status_payload()
            if err:
                payload["ok"] = False
                payload["error"] = err
                self._json(400, payload)
                return
            self._json(200, payload)
            return
        self._json(404, {"ok": False})

    def do_GET(self) -> None:
        if (self.headers.get("Upgrade") or "").lower() == "websocket":
            self._websocket()
            return
        parsed = urlparse(self.path)
        path = parsed.path or "/"
        if path == "/api/status":
            self._json(200, status_payload())
            return
        if path in ("/", "/index.html"):
            if has_web_build():
                self._file(web_dir() / "index.html", no_store=True)
                return
            self._file(Path(STATE["lobby"]), no_store=True)
            return
        if path == "/lobby" or path == "/lobby.html":
            self._file(Path(STATE["lobby"]), no_store=True)
            return
        rel = path.lstrip("/").replace("\\", "/")
        if ".." in rel.split("/"):
            self._json(400, {"ok": False, "error": "bad path"})
            return
        target = (web_dir() / rel).resolve()
        root = web_dir()
        if has_web_build() and str(target).startswith(str(root)) and target.is_file():
            self._file(target, no_store=target.suffix in {".html", ".js", ".pck"})
            return
        self._json(404, {"ok": False, "error": "missing"})

    def _file(self, path: Path, no_store: bool = False) -> None:
        if not path.is_file():
            self._json(404, {"ok": False})
            return
        data = path.read_bytes() if path.stat().st_size < 4_000_000 else None
        mime = MIME.get(path.suffix.lower(), "application/octet-stream")
        size = path.stat().st_size
        rng = self.headers.get("Range") or ""
        start, end = 0, size - 1
        code = 200
        if rng.startswith("bytes=") and "-" in rng:
            a, b = rng[6:].split("-", 1)
            try:
                if a:
                    start = int(a)
                if b:
                    end = int(b)
            except ValueError:
                start, end = 0, size - 1
            else:
                end = min(end, size - 1)
                if start > end or start < 0:
                    self.send_response(416)
                    self.send_header("Content-Range", f"bytes */{size}")
                    self.end_headers()
                    return
                code = 206
        length = end - start + 1
        try:
            self.send_response(code)
            self.send_header("Content-Type", mime)
            self.send_header("Content-Length", str(length))
            self.send_header("Accept-Ranges", "bytes")
            self.send_header("Cache-Control", "no-store" if no_store else "public, max-age=60")
            if code == 206:
                self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
            self.end_headers()
            if data is not None:
                self.wfile.write(data[start : end + 1])
                return
            with path.open("rb") as f:
                f.seek(start)
                left = length
                while left > 0:
                    chunk = f.read(min(1024 * 256, left))
                    if not chunk:
                        break
                    self.wfile.write(chunk)
                    left -= len(chunk)
        except (ConnectionAbortedError, ConnectionResetError, BrokenPipeError, TimeoutError, OSError):
            return

    def _websocket(self) -> None:
        key = (self.headers.get("Sec-WebSocket-Key") or "").strip()
        if not key:
            self._json(400, {"ok": False, "error": "missing websocket key"})
            return
        parsed = urlparse(self.path)
        query = parse_qs(parsed.query)
        self.send_response(101)
        self.send_header("Upgrade", "websocket")
        self.send_header("Connection", "Upgrade")
        self.send_header("Sec-WebSocket-Accept", ws_accept(key))
        self.end_headers()
        self.close_connection = True
        self.wfile.flush()
        sock = self.connection
        sock.settimeout(None)
        client: Client | None = None
        room = (query.get("room") or [""])[0].strip().upper()
        want_host = (query.get("role") or [""])[0].strip().lower() == "host"
        try:
            while not STATE["stop"]:
                try:
                    opcode, payload = decode_frame(sock, idle_sec=20)
                except TimeoutError:
                    send_raw(sock, b"ping", opcode=9)
                    continue
                if opcode == 8:
                    break
                if opcode == 9:
                    send_raw(sock, payload, opcode=10)
                    continue
                if opcode == 10:
                    continue
                if opcode not in (1, 2):
                    continue
                try:
                    msg = json.loads(payload.decode("utf-8"))
                except (UnicodeDecodeError, json.JSONDecodeError):
                    continue
                if not isinstance(msg, dict):
                    continue
                kind = str(msg.get("t") or "")
                if client is None:
                    room = str(msg.get("room") or room or "").strip().upper()
                    if str(msg.get("role") or "").lower() == "host":
                        want_host = True
                    if not room:
                        room = new_room()
                    client = Client(sock, room, want_host)
                    try:
                        client, peers = HUB.join(client)
                    except ValueError as exc:
                        send_raw(sock, json.dumps({"t": "err", "why": str(exc)}).encode("utf-8"))
                        break
                    bases = http_bases()
                    hello = {
                        "t": "hello",
                        "room": client.room,
                        "hosting": client.host,
                        "url": join_url(client.room, bases[0] if bases else ""),
                        "lan_url": join_url(client.room, f"http://{lan_ip()}:{STATE['port']}") if lan_ip() else "",
                        "public_url": join_url(client.room, str(STATE.get("public_url") or STATE.get("public_base") or "").rstrip("/"))
                        if (STATE.get("public_url") or STATE.get("public_base"))
                        else "",
                        "local_url": join_url(client.room, f"http://127.0.0.1:{STATE['port']}"),
                        "web_build": has_web_build(),
                    }
                    client.send(hello)
                    if len(peers) >= 2:
                        for p in peers:
                            p.send({"t": "peer"})
                    continue
                if kind == "hello":
                    continue
                if kind in ("pick", "go", "in", "say", "mic"):
                    if kind == "mic" and len(str(msg.get("d", ""))) > 12000:
                        continue
                    if kind == "say":
                        msg["text"] = str(msg.get("text", ""))[:140]
                    for other in HUB.others(client):
                        other.send(msg)
        except (ConnectionError, OSError, TimeoutError, struct.error):
            pass
        finally:
            if client is not None:
                rest = HUB.leave(client)
                client.alive = False
                for p in rest:
                    p.send({"t": "left"})
            try:
                sock.close()
            except OSError:
                pass


def shutdown_soon() -> None:
    time.sleep(0.2)
    STATE["stop"] = True
    stop_tunnel()
    httpd = STATE.get("httpd")
    if httpd is not None:
        threading.Thread(target=httpd.shutdown, daemon=True).start()


def stop_tunnel() -> None:
    proc = STATE.get("tunnel")
    STATE["tunnel"] = None
    STATE["public_url"] = ""
    if proc is None:
        return
    try:
        proc.terminate()
    except OSError:
        pass
    try:
        proc.wait(timeout=3)
    except Exception:
        try:
            proc.kill()
        except OSError:
            pass


def _which_tunnel() -> list[str] | None:
    port = int(STATE["port"])
    local = f"http://127.0.0.1:{port}"
    cloud = shutil.which("cloudflared") or shutil.which("cloudflared.exe")
    if cloud:
        return [cloud, "tunnel", "--no-autoupdate", "--url", local]
    ngrok = shutil.which("ngrok") or shutil.which("ngrok.exe")
    if ngrok:
        return [ngrok, "http", str(port), "--log", "stdout"]
    return None


_TUNNEL_URL_RE = re.compile(
    r"https://[a-zA-Z0-9.-]+\.(?:trycloudflare\.com|ngrok[-a-z0-9]*\.(?:app|dev|io))"
)


def _tunnel_url_in(text: str) -> str:
    found = _TUNNEL_URL_RE.search(text or "")
    return found.group(0) if found else ""


def start_tunnel() -> str:
    existing = str(STATE.get("public_url") or "").strip()
    if existing:
        return ""
    cmd = _which_tunnel()
    if not cmd:
        return "Install cloudflared (or ngrok) and run tools/start_play_public.bat"
    try:
        proc = subprocess.Popen(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
    except OSError as exc:
        return str(exc)
    STATE["tunnel"] = proc
    lines: list[str] = []

    def _drain() -> None:
        assert proc.stdout is not None
        for line in proc.stdout:
            lines.append(line)
            sys.stderr.write("[tunnel] " + line)
            url = _tunnel_url_in(line)
            if url and not STATE.get("public_url"):
                STATE["public_url"] = url

    threading.Thread(target=_drain, daemon=True).start()
    deadline = time.time() + 15
    url = ""
    while time.time() < deadline and proc.poll() is None:
        url = str(STATE.get("public_url") or "")
        if not url:
            url = _tunnel_url_in("".join(lines))
        if not url and "ngrok" in cmd[0].lower():
            url = _ngrok_api_url()
        if url:
            STATE["public_url"] = url
            return ""
        time.sleep(0.2)
    stop_tunnel()
    return "Could not get a public URL from the tunnel"


def _ngrok_api_url() -> str:
    try:
        import urllib.request

        with urllib.request.urlopen("http://127.0.0.1:4040/api/tunnels", timeout=2) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        for t in data.get("tunnels") or []:
            pub = str(t.get("public_url") or "")
            if pub.startswith("https://"):
                return pub
    except Exception:
        return ""
    return ""


class QuietServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True

    def handle_error(self, request, client_address):
        exc = sys.exc_info()[1]
        if isinstance(exc, (ConnectionAbortedError, ConnectionResetError, BrokenPipeError, TimeoutError)):
            return
        if isinstance(exc, OSError) and getattr(exc, "winerror", None) in (10053, 10054, 10058):
            return
        super().handle_error(request, client_address)


def write_pid() -> None:
    try:
        PID_PATH.write_text(str(os.getpid()), encoding="utf-8")
    except OSError:
        pass


def clear_pid() -> None:
    try:
        if PID_PATH.is_file():
            PID_PATH.unlink()
    except OSError:
        pass


def main() -> int:
    parser = argparse.ArgumentParser(description="Syndicate play server")
    parser.add_argument("--port", type=int, default=0)
    parser.add_argument("--bind", default="")
    parser.add_argument("--public-base", default="")
    parser.add_argument("--web-dir", default="")
    parser.add_argument("--tunnel", action="store_true")
    args = parser.parse_args()
    cfg = _cfg_load(HERE / "config.json")
    STATE["port"] = int(args.port or cfg.get("port") or 8787)
    STATE["bind"] = str(args.bind or cfg.get("bind") or "0.0.0.0")
    STATE["public_base"] = str(args.public_base or cfg.get("public_base") or "").rstrip("/")
    STATE["web_dir"] = Path(args.web_dir or cfg.get("web_dir") or (ROOT / "build" / "web"))
    if not STATE["web_dir"].is_absolute():
        STATE["web_dir"] = (ROOT / STATE["web_dir"]).resolve()
    write_pid()
    try:
        httpd = QuietServer((STATE["bind"], int(STATE["port"])), Handler)
    except OSError as exc:
        sys.stderr.write(f"Could not bind {STATE['bind']}:{STATE['port']}: {exc}\n")
        return 1
    STATE["httpd"] = httpd
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    if args.tunnel or bool(cfg.get("tunnel")):
        err = start_tunnel()
        if err:
            sys.stderr.write(err + "\n")
    bases = http_bases()
    def _say(line: str) -> None:
        print(line, flush=True)

    _say("Syndicate play server")
    _say(f"  Local   {bases[-1]}/")
    if lan_ip():
        _say(f"  LAN     http://{lan_ip()}:{STATE['port']}/")
    if STATE.get("public_url") or STATE.get("public_base"):
        _say(f"  Public  {(STATE.get('public_url') or STATE.get('public_base')).rstrip('/')}/")
    _say(f"  Web     {'ready  (build/web)' if has_web_build() else 'missing - run tools/export_web.bat for browser play'}")
    _say("  In game: ONLINE HOST copies a join link. ONLINE JOIN pastes it.")
    _say("  Offline: close this window or run tools/stop_play.bat")
    _say("  Update:  tools/export_web.bat, then restart this server (or just refresh after overwrite)")
    try:
        while not STATE["stop"]:
            time.sleep(0.4)
    except KeyboardInterrupt:
        STATE["stop"] = True
    finally:
        STATE["stop"] = True
        stop_tunnel()
        httpd.shutdown()
        httpd.server_close()
        clear_pid()
        print("Play server stopped.", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
