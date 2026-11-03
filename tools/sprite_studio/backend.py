"""Sprite Studio network backend: token, LAN bind, live stamp for Godot."""
from __future__ import annotations

import hashlib
import os
import secrets
import socket
from http.server import BaseHTTPRequestHandler
from urllib.parse import parse_qs, urlparse

from catalog import WORK, load_json, save_json

AUTH_PATH = WORK / "auth.json"
COOKIE = "studio_token"
PW_PREFIX = "syndicate-studio|"


def bind_host() -> str:
    return os.environ.get("STUDIO_BIND", "0.0.0.0").strip() or "0.0.0.0"


def bind_port(default: int = 8765) -> int:
    raw = os.environ.get("STUDIO_PORT", "").strip()
    if not raw:
        return default
    try:
        value = int(raw)
    except ValueError:
        return default
    return value if 1 <= value <= 65535 else default


def _auth_data() -> dict:
    data = load_json(AUTH_PATH, {}) or {}
    return data if isinstance(data, dict) else {}


def _save_auth(data: dict) -> None:
    save_json(AUTH_PATH, data)


def hash_password(password: str) -> str:
    return hashlib.sha256((PW_PREFIX + password).encode("utf-8")).hexdigest()


def ensure_token() -> str:
    env = os.environ.get("STUDIO_TOKEN", "").strip()
    if env:
        return env
    data = _auth_data()
    token = str(data.get("token") or "").strip()
    if not token:
        token = secrets.token_urlsafe(18)
        data["token"] = token
        _save_auth(data)
    return token


def has_password() -> bool:
    env = os.environ.get("STUDIO_PASSWORD", "").strip()
    if env:
        return True
    return bool(str(_auth_data().get("password_hash") or "").strip())


def password_matches(password: str) -> bool:
    got = str(password or "")
    env = os.environ.get("STUDIO_PASSWORD", "").strip()
    if env:
        return secrets.compare_digest(got.encode("utf-8"), env.encode("utf-8"))
    stored = str(_auth_data().get("password_hash") or "").strip()
    if not stored or not got:
        return False
    return secrets.compare_digest(stored, hash_password(got))


def set_password(password: str, old: str = "") -> None:
    pw = str(password or "").strip()
    if len(pw) < 4:
        raise ValueError("Password must be at least 4 characters.")
    if has_password() and not password_matches(old) and not os.environ.get("STUDIO_PASSWORD"):
        raise ValueError("Current password is wrong.")
    data = _auth_data()
    data["token"] = str(data.get("token") or secrets.token_urlsafe(18))
    data["password_hash"] = hash_password(pw)
    _save_auth(data)


def rotate_token() -> str:
    data = _auth_data()
    token = secrets.token_urlsafe(18)
    data["token"] = token
    _save_auth(data)
    return token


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


def public_urls(port: int, token: str = "", with_token: bool = False) -> list[str]:
    q = f"?token={token}" if with_token and token else ""
    urls = [f"http://127.0.0.1:{port}/{q}"]
    ip = lan_ip()
    if ip:
        urls.append(f"http://{ip}:{port}/{q}")
    return urls


def _header_token(handler: BaseHTTPRequestHandler) -> str:
    raw = handler.headers.get("Authorization") or ""
    if raw.lower().startswith("bearer "):
        return raw[7:].strip()
    return (handler.headers.get("X-Studio-Token") or "").strip()


def _cookie_token(handler: BaseHTTPRequestHandler) -> str:
    raw = handler.headers.get("Cookie") or ""
    for part in raw.split(";"):
        key, _, value = part.strip().partition("=")
        if key == COOKIE:
            return value.strip()
    return ""


def _query_token(handler: BaseHTTPRequestHandler) -> str:
    q = parse_qs(urlparse(handler.path).query)
    values = q.get("token") or []
    return str(values[0]).strip() if values else ""


def request_token(handler: BaseHTTPRequestHandler) -> str:
    return _header_token(handler) or _cookie_token(handler) or _query_token(handler)


def is_local_client(handler: BaseHTTPRequestHandler) -> bool:
    host = handler.client_address[0] if handler.client_address else ""
    return host in ("127.0.0.1", "::1", "localhost")


def tokens_match(got: str, expected: str) -> bool:
    if not got or not expected:
        return False
    left = got.encode("utf-8")
    right = expected.encode("utf-8")
    if len(left) != len(right):
        return False
    return secrets.compare_digest(left, right)


def is_public_path(path: str) -> bool:
    if path in ("/", "/index.html", "/app.js", "/styles.css", "/apply_scope.js", "/review.js", "/favicon.ico"):
        return True
    return path.startswith("/static/")


def authorized(handler: BaseHTTPRequestHandler, path: str, method: str) -> bool:
    if method == "GET" and is_public_path(path):
        return True
    if method == "POST" and path == "/api/login":
        return True
    if is_local_client(handler):
        return True
    return tokens_match(request_token(handler), ensure_token())


def cors_headers(handler: BaseHTTPRequestHandler) -> None:
    handler.send_header("Access-Control-Allow-Origin", "*")
    handler.send_header("Access-Control-Allow-Methods", "GET,POST,OPTIONS")
    handler.send_header(
        "Access-Control-Allow-Headers",
        "Content-Type, Authorization, X-Studio-Token",
    )
