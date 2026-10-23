"""Smoke-test the play-server WebSocket room relay."""
from __future__ import annotations

import json
import socket
import threading
import time
import urllib.request

import serve


def _handshake(port: int, role: str, room: str) -> socket.socket:
    sock = socket.create_connection(("127.0.0.1", port), timeout=3)
    key = "dGhlIHNhbXBsZSBub25jZQ=="
    req = (
        f"GET /ws?room={room}&role={role} HTTP/1.1\r\n"
        "Host: 127.0.0.1\r\n"
        "Upgrade: websocket\r\n"
        "Connection: Upgrade\r\n"
        f"Sec-WebSocket-Key: {key}\r\n"
        "Sec-WebSocket-Version: 13\r\n"
        "\r\n"
    )
    sock.sendall(req.encode("ascii"))
    buf = b""
    while b"\r\n\r\n" not in buf:
        chunk = sock.recv(4096)
        if not chunk:
            raise ConnectionError("handshake closed")
        buf += chunk
    if b"101" not in buf.split(b"\r\n", 1)[0]:
        raise RuntimeError(buf[:200])
    return sock


def _send(sock: socket.socket, msg: dict) -> None:
    sock.sendall(serve.encode_frame(json.dumps(msg).encode("utf-8"), 1))


def _recv_until(sock: socket.socket, kind: str, box: list, timeout: float = 3.0) -> dict:
    sock.settimeout(timeout)
    deadline = time.time() + timeout
    while time.time() < deadline:
        op, payload = serve.decode_frame(sock)
        if op not in (1, 2):
            continue
        msg = json.loads(payload.decode("utf-8"))
        box.append(msg)
        if msg.get("t") == kind:
            return msg
    raise TimeoutError(f"no {kind} in {box}")


def main() -> int:
    httpd = serve.QuietServer(("127.0.0.1", 0), serve.Handler)
    port = httpd.server_address[1]
    serve.STATE["port"] = port
    serve.STATE["bind"] = "127.0.0.1"
    serve.STATE["stop"] = False
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{port}/api/status", timeout=2) as resp:
            status = json.loads(resp.read().decode("utf-8"))
        assert status.get("ok") is True, status
        with urllib.request.urlopen(f"http://127.0.0.1:{port}/") as resp:
            page = resp.read().decode("utf-8", errors="replace")
        assert "SYNDICATE" in page
        room = "TEST01"
        host = _handshake(port, "host", room)
        _send(host, {"t": "hello", "role": "host", "room": room})
        host_box: list = []
        hello = _recv_until(host, "hello", host_box)
        assert hello.get("hosting") is True, hello
        guest = _handshake(port, "guest", room)
        _send(guest, {"t": "hello", "role": "guest", "room": room})
        guest_box: list = []
        _recv_until(guest, "hello", guest_box)
        _recv_until(guest, "peer", guest_box)
        _recv_until(host, "peer", host_box)
        _send(host, {"t": "pick", "side": 0, "fid": "byte_brawler", "alt": 1})
        pick = _recv_until(guest, "pick", guest_box)
        assert pick.get("fid") == "byte_brawler", pick
        print("relay ok")
        return 0
    finally:
        serve.STATE["stop"] = True
        httpd.shutdown()
        httpd.server_close()


if __name__ == "__main__":
    raise SystemExit(main())
