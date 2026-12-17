from __future__ import annotations

import hashlib
import json
import re
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any

from dateutil.relativedelta import relativedelta
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey, Ed25519PublicKey

from .crypto import public_key_kid, sign_jws, verify_jws

PLANS = {
    "60d": "60 días",
    "120d": "120 días",
    "6m": "6 meses calendario",
    "1y": "1 año calendario",
    "lifetime": "Ilimitada",
}
THUMBPRINT_RE = re.compile(r"^[0-9a-f]{64}$")


def parse_activation_request(raw: bytes) -> dict[str, Any]:
    if len(raw) > 16_384:
        raise ValueError("La solicitud es demasiado grande")
    data = json.loads(raw.decode("utf-8"))
    if not isinstance(data, dict):
        raise ValueError("La solicitud debe ser un objeto JSON")
    required = ("format", "version", "request_id", "product_id", "platform", "device_key_thumbprint")
    if any(key not in data for key in required):
        raise ValueError("Faltan campos obligatorios en la solicitud")
    if data["format"] != "LM-REQUEST" or data["version"] != 1:
        raise ValueError("Formato o versión de solicitud no admitidos")
    if not isinstance(data["product_id"], str) or not data["product_id"].strip():
        raise ValueError("product_id no válido")
    if data["platform"] not in {"android", "windows", "macos", "ios", "linux"}:
        raise ValueError("Plataforma no admitida")
    if not isinstance(data["device_key_thumbprint"], str) or not THUMBPRINT_RE.fullmatch(data["device_key_thumbprint"]):
        raise ValueError("Huella de clave del dispositivo inválida")
    try:
        uuid.UUID(str(data["request_id"]))
    except ValueError as exc:
        raise ValueError("request_id debe ser un UUID") from exc
    return data


def _expiry(plan: str, issued_at: datetime) -> datetime | None:
    if plan == "60d":
        return issued_at + timedelta(days=60)
    if plan == "120d":
        return issued_at + timedelta(days=120)
    if plan == "6m":
        return issued_at + relativedelta(months=6)
    if plan == "1y":
        return issued_at + relativedelta(years=1)
    if plan == "lifetime":
        return None
    raise ValueError("Plan no reconocido")


def issue_license(
    request: dict[str, Any],
    *,
    customer_ref: str,
    plan: str,
    issuer_id: str,
    private_key: Ed25519PrivateKey,
    public_key: Ed25519PublicKey,
    now: datetime | None = None,
) -> tuple[str, dict[str, Any]]:
    if plan not in PLANS:
        raise ValueError("Plan no reconocido")
    issued = (now or datetime.now(timezone.utc)).astimezone(timezone.utc).replace(microsecond=0)
    expiry = _expiry(plan, issued)
    license_id = f"lic_{uuid.uuid4().hex}"
    kid = public_key_kid(public_key)
    payload: dict[str, Any] = {
        "iss": issuer_id,
        "aud": request["product_id"],
        "sub": license_id,
        "jti": license_id,
        "ver": 1,
        "customer_ref": customer_ref.strip(),
        "device_key_thumbprint": request["device_key_thumbprint"],
        "platform": request["platform"],
        "plan": plan,
        "iat": int(issued.timestamp()),
        "nbf": int(issued.timestamp()),
        "features": ["core"],
    }
    if expiry is not None:
        payload["exp"] = int(expiry.timestamp())
    token = sign_jws(payload, private_key, kid)
    audit = {
        "license_id": license_id,
        "product_id": request["product_id"],
        "customer_ref": customer_ref.strip(),
        "platform": request["platform"],
        "plan": plan,
        "issued_at": issued.isoformat(),
        "expires_at": expiry.isoformat() if expiry else None,
        "kid": kid,
        "token_sha256": hashlib.sha256(token.encode("ascii")).hexdigest(),
    }
    return token, audit


def validate_license_offline(
    token: str,
    *,
    public_keys: dict[str, Ed25519PublicKey],
    issuer_id: str,
    product_id: str,
    platform: str,
    local_device_thumbprint: str,
    now: datetime | None = None,
) -> dict[str, Any]:
    _, payload = verify_jws(token, public_keys)
    if payload.get("iss") != issuer_id:
        raise ValueError("Emisor incorrecto")
    if payload.get("aud") != product_id:
        raise ValueError("La licencia pertenece a otro producto")
    if payload.get("platform") != platform:
        raise ValueError("La licencia pertenece a otra plataforma")
    if payload.get("device_key_thumbprint") != local_device_thumbprint:
        raise ValueError("La licencia pertenece a otra instalación")
    if payload.get("ver") != 1 or payload.get("plan") not in PLANS:
        raise ValueError("Versión o plan no válido")
    current = int((now or datetime.now(timezone.utc)).timestamp())
    issued_at = payload.get("iat")
    nbf = payload.get("nbf")
    if not isinstance(issued_at, int) or not isinstance(nbf, int):
        raise ValueError("Fechas de emisión o inicio no válidas")
    if issued_at > current + 300 or nbf > current + 300:
        raise ValueError("La licencia tiene una fecha futura no válida")
    if current < nbf:
        raise ValueError("La licencia todavía no está vigente")
    exp = payload.get("exp")
    if payload.get("plan") == "lifetime":
        if exp is not None:
            raise ValueError("La licencia ilimitada no debe incluir exp")
    elif not isinstance(exp, int) or exp <= nbf or current >= exp:
        raise ValueError("La licencia ha vencido o carece de fecha válida")
    return payload
