# License Manager

Panel web privado para emitir licencias firmadas que las aplicaciones cliente validan **sin conexión**.

> Estado: backend MVP, SDK Flutter inicial y piloto de integración incorporados. La CI del piloto ha completado correctamente análisis, pruebas de interoperabilidad y compilaciones de APK Android y Windows. Aún faltan las pruebas manuales en dispositivos/equipos reales y los controles de seguridad previos a producción. No utilizar para emisión comercial.

## Políticas de seguridad

Consulta las [políticas oficiales](docs/security-policies.md) y las [instrucciones para agentes](AGENTS.md) antes de modificar el proyecto.

## Contexto del proyecto

Consulta [docs/CONTEXTO_PROYECTO.md](docs/CONTEXTO_PROYECTO.md) para conocer la arquitectura, el contrato criptográfico, el estado comprobado del SDK y del piloto, la versión local de Flutter acordada (3.38.5 stable) y los próximos pasos.

## Objetivo

Administrar desde un único panel productos, clientes, solicitudes de activación, planes y licencias. Cada aplicación genera un archivo de solicitud (.req), el propietario lo carga en el panel, selecciona el plan y descarga un archivo firmado (.lic). La app verifica la firma localmente y comprueba que la licencia corresponde al producto y a esa instalación.

## Decisiones técnicas

- Backend/panel: Python 3.12+, FastAPI y plantillas Jinja2.
- Firma: Ed25519 en JWS Compact Serialization (alg=EdDSA, kid), conforme a RFC 8037 / RFC 7515.
- Contraseñas: Argon2id.
- Persistencia inicial: SQLite para el MVP; PostgreSQL para despliegues multiusuario.
- Activación cliente: importar archivo .lic; ninguna llamada de red desde la aplicación.
- Identidad de instalación: clave Ed25519 por instalación, conservada mediante almacenamiento seguro del sistema y vinculada por SHA-256 del DER SubjectPublicKeyInfo. No basar el diseño en un IMEI o serial físico.
- SDK Flutter: packages/license_sdk; validación local del contrato LM-REQUEST v1 / LM-LICENSE v1.

## Inicio local del backend

1. Requiere Python 3.12 o posterior.
2. Crea un entorno virtual e instala dependencias:

   ~~~bash
   cd backend
   python -m venv .venv
   # Windows PowerShell: .venv\Scripts\Activate.ps1
   # macOS/Linux: source .venv/bin/activate
   pip install -r requirements.txt
   ~~~

3. Genera el par Ed25519 en tu equipo seguro:

   ~~~bash
   python scripts/generate_keys.py --out-dir ./keys
   ~~~

   El script solicita una contraseña para cifrar la clave privada. Conserva una copia de seguridad segura. **No subas keys/ a GitHub ni compartas la clave privada.** La clave pública sí se puede distribuir con las aplicaciones.

4. Genera el hash Argon2id de la contraseña administrativa:

   ~~~bash
   python scripts/hash_password.py
   ~~~

5. Copia .env.example a .env y configura SESSION_SECRET, ADMIN_USERNAME, ADMIN_PASSWORD_HASH, LICENSE_PRIVATE_KEY_PATH, LICENSE_PRIVATE_KEY_PASSWORD, LICENSE_PUBLIC_KEY_PATH y ALLOWED_PRODUCT_IDS.
6. Inicia el panel:

   ~~~bash
   uvicorn app.main:app --reload
   ~~~

7. Abre http://127.0.0.1:8000/login.

## Flujo de activación

- El SDK crea la identidad de instalación y exporta un JSON .req con producto, plataforma y huella SHA-256 de la clave pública.
- El operador carga el .req, escribe una referencia del cliente y elige 60 días, 120 días, 6 meses, 1 año o ilimitada.
- El panel crea un JWS firmado y descarga un .lic.
- El SDK importa el .lic, verifica JWS, emisor, producto, plataforma, fechas y huella de instalación sin usar la red.

## SDK Flutter

Paquete inicial: packages/license_sdk.

En una aplicación Flutter, configura la dependencia por ruta:

~~~yaml
dependencies:
  license_sdk:
    path: ../LicenceManager/packages/license_sdk
~~~

Después de configurar LICENSE_PUBLIC_KEY_PATH en backend/.env, desde la carpeta backend ejecuta:

~~~
python scripts/export_public_key_for_sdk.py
~~~

El comando devuelve kid y public_key_base64url, que son los únicos datos de la clave del emisor que se copian en la aplicación. No imprime ni carga la clave privada.

Ejemplo de configuración con un vector público de prueba de RFC 8032 (reemplazar por la clave propia):

~~~dart
final manager = LicenseManager(
  productId: 'com.example.inventory',
  issuerId: 'https://licenses.example.com',
  platform: 'android', // o windows
  trustedPublicKeys: {
    '21fe31dfa154a261': '11qYAYKxCrfVS_7TyWQHOg7hcvPapiMlrwIaaPcHURo',
  },
);

final requestJson = await manager.createActivationRequestFile();
final license = await manager.importLicense(licenseFileContents);
final status = await manager.checkLicense();
~~~

El selector de archivos y la escritura en Descargas pertenecen a la aplicación anfitriona. El SDK recibe/devuelve contenido para mantener la integración independiente del plugin de archivos elegido.

Consulta packages/license_sdk/README.md y docs/sdk-flutter.md para instalación, contrato, claves públicas, almacenamiento seguro, limitaciones y pruebas. El flujo CI de GitHub Actions ejecuta flutter analyze y flutter test cuando cambian los archivos del paquete. El piloto de examples/flutter_license_demo añade pruebas cruzadas con el backend y compilaciones Android/Windows usando Flutter 3.38.5 stable.

## Estructura

- docs/architecture.md: arquitectura, componentes y flujo.
- docs/license-format.md: contrato de .req y .lic.
- docs/sdk-flutter.md: contrato e integración del SDK.
- docs/security.md: límites, controles y tareas previas a producción.
- docs/CONTEXTO_PROYECTO.md: contexto consolidado y actualizado para continuar el desarrollo.
- backend/app/crypto.py: generación/verificación JWS Ed25519.
- backend/app/license_service.py: validación de solicitudes y creación de licencias.
- backend/app/main.py: panel privado inicial.
- backend/scripts/export_public_key_for_sdk.py: exporta la clave pública en formato apto para el SDK.
- backend/tests/: pruebas criptográficas y de licencias.
- packages/license_sdk/: SDK Flutter reutilizable.
- examples/flutter_license_demo/: piloto de interoperabilidad del backend y SDK.
- .github/workflows/flutter-sdk.yml: análisis estático y pruebas del SDK.
- .github/workflows/license-demo.yml: análisis, interoperabilidad y builds debug Android/Windows.

## Importante

Una licencia completamente offline no se puede revocar instantáneamente en un equipo que nunca vuelve a conectarse. La revocación del panel sirve para el historial y para impedir futuras emisiones/renovaciones; para propagar revocaciones a instalaciones offline hará falta distribuir una lista firmada en una actualización o al importar otra licencia.

El SDK inicial persiste una semilla Ed25519 en flutter_secure_storage y vuelve a derivar la clave cuando se inicia. No equivale a una clave privada no exportable protegida directamente por hardware. La seguridad también depende del dispositivo, la configuración de copias de seguridad y la integridad de la propia aplicación.
