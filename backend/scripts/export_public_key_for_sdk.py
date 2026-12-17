from __future__ import annotations

import base64
import hashlib
import json
import sys
from pathlib import Path

# Permite ejecutar este archivo desde backend/scripts sin instalar el proyecto.
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey

from app.config import settings


def main() -> None:
    public_key = serialization.load_pem_public_key(
        settings.public_key_path.read_bytes()
    )
    if not isinstance(public_key, Ed25519PublicKey):
        raise SystemExit("La clave pública configurada no es Ed25519.")

    raw = public_key.public_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PublicFormat.Raw,
    )
    kid = hashlib.sha256(raw).hexdigest()[:16]
    public_key_base64url = base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")

    # Estos datos son públicos y se pueden incorporar a la configuración del SDK.
    # El script nunca abre ni imprime la clave privada.
    print(json.dumps(
        {
            "kid": kid,
            "public_key_base64url": public_key_base64url,
            "algorithm": "EdDSA",
            "key_type": "Ed25519",
        },
        indent=2,
    ))


if __name__ == "__main__":
    main()
