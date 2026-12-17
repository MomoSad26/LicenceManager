from __future__ import annotations

import argparse
import getpass
from pathlib import Path

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey


def main() -> None:
    parser = argparse.ArgumentParser(description="Genera el par de claves Ed25519 del emisor")
    parser.add_argument("--out-dir", default="./keys")
    args = parser.parse_args()
    out = Path(args.out_dir)
    out.mkdir(parents=True, exist_ok=True)
    if (out / "issuer-private.pem").exists() or (out / "issuer-public.pem").exists():
        raise SystemExit("Ya existen archivos de clave. Usa otra carpeta para evitar sobrescribirlos.")
    password = getpass.getpass("Contraseña para cifrar la clave privada (mínimo 16 caracteres): ")
    confirm = getpass.getpass("Repite la contraseña: ")
    if password != confirm or len(password) < 16:
        raise SystemExit("Las contraseñas no coinciden o son demasiado cortas.")
    private = Ed25519PrivateKey.generate()
    private_bytes = private.private_bytes(
        serialization.Encoding.PEM,
        serialization.PrivateFormat.PKCS8,
        serialization.BestAvailableEncryption(password.encode("utf-8")),
    )
    public_bytes = private.public_key().public_bytes(
        serialization.Encoding.PEM,
        serialization.PublicFormat.SubjectPublicKeyInfo,
    )
    private_path = out / "issuer-private.pem"
    public_path = out / "issuer-public.pem"
    private_path.write_bytes(private_bytes)
    public_path.write_bytes(public_bytes)
    try:
        private_path.chmod(0o600)
    except OSError:
        pass
    print(f"Clave privada cifrada: {private_path}")
    print(f"Clave pública para incluir en apps: {public_path}")
    print("IMPORTANTE: crea una copia de seguridad cifrada y no compartas ni subas la clave privada.")


if __name__ == "__main__":
    main()
