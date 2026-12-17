# License Manager

Panel web privado para emitir licencias firmadas que las aplicaciones cliente validan **sin conexión**.

> Estado: arquitectura inicial + MVP de emisión en desarrollo. No usar en producción hasta completar la lista de seguridad de `docs/security.md` y revisar la implementación.

## Objetivo

Administrar desde un único panel productos, clientes, solicitudes de activación, planes y licencias. Cada aplicación genera un archivo de solicitud (`.req`), el propietario lo carga en el panel, selecciona el plan y descarga un archivo firmado (`.lic`). La app verifica la firma localmente y comprueba que la licencia corresponde al producto y a esa instalación.

## Decisiones técnicas

- Backend/panel: Python 3.12+, FastAPI y plantillas Jinja2.
- Firma: Ed25519 en JWS Compact Serialization (`alg=EdDSA`, `kid`), conforme a RFC 8037 / RFC 7515.
- Contraseñas: Argon2id.
- Persistencia inicial: SQLite para el MVP; PostgreSQL para despliegues multiusuario.
- Activación cliente: importar archivo `.lic`; ninguna llamada de red desde la aplicación.
- Identidad de instalación: huella SHA-256 de una clave pública generada por la app y mantenida junto a la clave privada en el almacén seguro de la plataforma. No basar el diseño en un IMEI o serial físico.

## Inicio local

1. Requiere Python 3.12 o posterior.
2. Crea un entorno virtual e instala dependencias:

   ```bash
   cd backend
   python -m venv .venv
   # Windows PowerShell: .venv\\Scripts\\Activate.ps1
   # macOS/Linux: source .venv/bin/activate
   pip install -r requirements.txt
   ```

3. Genera el par Ed25519 en tu equipo seguro:

   ```bash
   python scripts/generate_keys.py --out-dir ./keys
   ```

   El script solicita una contraseña para cifrar la clave privada. Conserva una copia de seguridad segura. **No subas `keys/` a GitHub ni compartas la clave privada.** La clave pública sí se puede distribuir con las aplicaciones.

4. Genera el hash Argon2id de la contraseña administrativa:

   ```bash
   python scripts/hash_password.py
   ```

5. Copia `.env.example` a `.env` y configura `SESSION_SECRET`, `ADMIN_USERNAME`, `ADMIN_PASSWORD_HASH`, `LICENSE_PRIVATE_KEY_PATH`, `LICENSE_PRIVATE_KEY_PASSWORD`, `LICENSE_PUBLIC_KEY_PATH` y `ALLOWED_PRODUCT_IDS`.
6. Inicia el panel:

   ```bash
   uvicorn app.main:app --reload
   ```

7. Abre `http://127.0.0.1:8000/login`.

## Flujo MVP

- El SDK de la app crea una clave de instalación y un `.req` que incluye producto, plataforma y huella SHA-256 de la clave pública.
- El operador carga el `.req`, escribe una referencia del cliente, elige 60 días, 120 días, 6 meses, 1 año o ilimitada.
- El panel crea un JWS firmado y descarga un `.lic`.
- El SDK cliente verifica JWS, emisor, producto, fechas y huella de instalación sin usar la red.

## Estructura

- `docs/architecture.md`: arquitectura, componentes y flujo.
- `docs/license-format.md`: contrato de `.req` y `.lic`.
- `docs/security.md`: límites, controles y tareas previas a producción.
- `backend/app/crypto.py`: generación/verificación JWS Ed25519.
- `backend/app/license_service.py`: validación de solicitudes y creación de licencias.
- `backend/app/main.py`: panel privado inicial.
- `backend/tests/`: pruebas criptográficas y de licencias.

## Importante

Una licencia completamente offline no se puede revocar instantáneamente en un equipo que nunca vuelve a conectarse. La revocación del panel sirve para el historial y para impedir futuras emisiones/renovaciones; para propagar revocaciones a instalaciones offline hará falta distribuir una lista firmada en una actualización o al importar otra licencia.
