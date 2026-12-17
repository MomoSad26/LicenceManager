"""Generate a cross-language test vector. Public RFC test keys ONLY."""
import base64
import hashlib
import json
import sys
import uuid
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import patch

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "backend"))
from app.crypto import public_key_kid
from app.license_service import issue_license, parse_activation_request, validate_license_offline

# RFC 8032 public test seeds. Never use these for real installations or issuance.
DEVICE_SEED = bytes.fromhex("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60")
ISSUER_SEED = bytes.fromhex("4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb")


def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def main():
    device = Ed25519PrivateKey.from_private_bytes(DEVICE_SEED)
    der = device.public_key().public_bytes(
        serialization.Encoding.DER, serialization.PublicFormat.SubjectPublicKeyInfo
    )
    request = {
        "format": "LM-REQUEST",
        "version": 1,
        "request_id": "7f9b2b8a-94a0-4c98-a7e7-1b69f0d13a1a",
        "product_id": "com.example.inventory",
        "platform": "android",
        "device_key_thumbprint": hashlib.sha256(der).hexdigest(),
        "device_label": "Piloto",
        "created_at": "2026-12-17T12:00:00Z",
    }
    request = parse_activation_request(json.dumps(request).encode())
    private = Ed25519PrivateKey.from_private_bytes(ISSUER_SEED)
    public = private.public_key()
    raw = public.public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw)
    kid = public_key_kid(public)
    now = datetime(2026, 12, 17, 12, tzinfo=timezone.utc)
    with patch("app.license_service.uuid.uuid4", return_value=uuid.UUID("12345678-1234-4234-8234-123456789abc")):
        token, _ = issue_license(
            request, customer_ref="PILOT", plan="60d",
            issuer_id="https://licenses.example.test",
            private_key=private, public_key=public, now=now,
        )
    validate_license_offline(
        token, public_keys={kid: public}, issuer_id="https://licenses.example.test",
        product_id=request["product_id"], platform=request["platform"],
        local_device_thumbprint=request["device_key_thumbprint"], now=now,
    )
    fixture = {"request": request, "test_device_seed": b64(DEVICE_SEED),
               "kid": kid, "public_key": b64(raw), "license": token}
    destination = ROOT / "examples/flutter_license_demo/test/fixtures/backend_license.json"
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(fixture, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
