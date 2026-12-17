from __future__ import annotations

import base64
import json
from pathlib import Path
from typing import Any

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import (
    Ed25519PrivateKey,
    Ed25519PublicKey,
)


def b64url_encode(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")


def b64url_decode(value: str) -> bytes:
    if not value or any(ch not in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_" for ch in value):
        raise ValueError("Base64URL inválido")
    return base64.urlsafe_b64decode(value + "=" * (-len(value) % 4))


def json_bytes(value: dict[str, Any]) -> bytes:
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"), sort_keys=True).encode("utf-8")


def load_private_key(path: Path, password: str) -> Ed25519PrivateKey:
    data = path.read_bytes()
    key = serialization.load_pem_private_key(data, password=password.encode("utf-8") if password else None)
    if not isinstance(key, Ed25519PrivateKey):
        raise TypeError("La clave privada configurada no es Ed25519")
    return key


def load_public_key(path: Path) -> Ed25519PublicKey:
    data = path.read_bytes()
    key = serialization.load_pem_public_key(data)
    if not isinstance(key, Ed25519PublicKey):
        raise TypeError("La clave pública configurada no es Ed25519")
    return key


def public_key_kid(public_key: Ed25519PublicKey) -> str:
    raw = public_key.public_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PublicFormat.Raw,
    )
    import hashlib
    return hashlib.sha256(raw).hexdigest()[:16]


def sign_jws(payload: dict[str, Any], private_key: Ed25519PrivateKey, kid: str) -> str:
    header = {"alg": "EdDSA", "kid": kid, "typ": "LM-LICENSE"}
    first = b64url_encode(json_bytes(header))
    second = b64url_encode(json_bytes(payload))
    signing_input = f"{first}.{second}".encode("ascii")
    signature = private_key.sign(signing_input)
    return f"{first}.{second}.{b64url_encode(signature)}"


def verify_jws(token: str, public_keys: dict[str, Ed25519PublicKey]) -> tuple[dict[str, Any], dict[str, Any]]:
    if len(token) > 32_000:
        raise ValueError("La licencia supera el tamaño máximo")
    parts = token.strip().split(".")
    if len(parts) != 3:
        raise ValueError("Formato JWS inválido")
    header_raw, payload_raw, signature_raw = map(b64url_decode, parts)
    header = json.loads(header_raw.decode("utf-8"))
    payload = json.loads(payload_raw.decode("utf-8"))
    if not isinstance(header, dict) or not isinstance(payload, dict):
        raise ValueError("Cabecera o payload no válidos")
    if header.get("alg") != "EdDSA" or header.get("typ") != "LM-LICENSE":
        raise ValueError("Algoritmo o tipo de licencia no permitido")
    kid = header.get("kid")
    if not isinstance(kid, str) or kid not in public_keys:
        raise ValueError("Clave de firma desconocida")
    if len(signature_raw) != 64:
        raise ValueError("Longitud de firma Ed25519 inválida")
    public_keys[kid].verify(signature_raw, f"{parts[0]}.{parts[1]}".encode("ascii"))
    return header, payload
