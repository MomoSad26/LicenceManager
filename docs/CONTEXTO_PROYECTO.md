# Contexto del proyecto — LicenceManager

> Documento de continuidad actualizado el 17 de diciembre de 2026. Es la referencia práctica para retomar el desarrollo en el repositorio oficial sin perder las decisiones técnicas ni el estado real del código.

## 1. Repositorio oficial

- Repositorio: [MomoSad26/LicenseManager](https://github.com/MomoSad26/LicenseManager)
- Propietario: \`MomoSad26\`
- Rama de trabajo: \`main\`
- El proyecto se conoce como **LicenceManager**; GitHub presenta el nombre canónico del repositorio como **LicenseManager**.
- Todo el desarrollo debe continuar en este repositorio. No crear otro repositorio para el mismo sistema.

## 2. Objetivo y alcance

Construir un sistema propio e independiente para administrar, emitir, firmar y validar licencias de todas las aplicaciones futuras del propietario. No debe depender del mecanismo de licencias de una aplicación anterior ni de proveedores externos.

El sistema debe permitir:

1. Registrar y administrar distintos productos.
2. Emitir licencias para clientes y definir planes y vencimientos.
3. Vincular cada licencia a una instalación concreta.
4. Firmar archivos de licencia desde un panel privado.
5. Validar licencias localmente y sin conexión a Internet.
6. Reutilizar la misma lógica desde un SDK común de Flutter.

La clave privada de emisión permanece exclusivamente bajo el control del operador y nunca debe llegar a las aplicaciones cliente.

## 3. Decisiones técnicas que deben respetarse

| Área | Decisión |
|---|---|
| Backend y panel | Python 3.12+, FastAPI y plantillas HTML/Jinja2 |
| Firma | Ed25519 |
| Contenedor de licencia | JWS Compact Serialization |
| Algoritmo JWS | \`EdDSA\` |
| Contraseñas de administrador | Argon2id |
| Activación | Intercambio offline de archivos \`.req\` y \`.lic\` |
| SDK inicial | Flutter, Android y Windows |
| Identidad de instalación | Par Ed25519 propio de cada instalación |
| Persistencia inicial | SQLite para el MVP |
| Persistencia futura | PostgreSQL si se necesita despliegue multiusuario |

No reemplazar el contrato criptográfico existente por uno inventado. Antes de cambiarlo, revisar \`docs/license-format.md\`, \`docs/architecture.md\` y \`docs/sdk-flutter.md\`.

## 4. Contrato de archivos y criptografía

### 4.1. Solicitud de activación \`.req\`

La solicitud es JSON UTF-8 con el formato \`LM-REQUEST\`, versión \`1\`. Contiene, según el contrato actual:

- \`format\` y \`version\`.
- \`request_id\` (UUID).
- \`product_id\`.
- \`platform\`.
- \`device_key_thumbprint\`.
- \`device_label\`.
- \`created_at\`.

La solicitud no contiene la semilla ni la clave privada de instalación. El archivo se entrega al administrador para que decida si emite la licencia.

### 4.2. Huella de instalación

La huella \`device_key_thumbprint\` es SHA-256 en hexadecimal minúsculo de la representación DER SubjectPublicKeyInfo de la clave pública Ed25519 de la instalación.

Para Ed25519, el DER se construye con el prefijo hexadecimal:

\`302a300506032b6570032100\`

seguido de los 32 bytes raw de la clave pública. **No** es el SHA-256 de los 32 bytes raw directamente.

### 4.3. Licencia \`.lic\`

La licencia es un JWS Compact UTF-8 de tres segmentos. La cabecera protegida utiliza:

- \`alg=EdDSA\`
- \`typ=LM-LICENSE\`
- \`kid\` para identificar la clave pública emisora.

El SDK debe verificar la firma sobre los bytes ASCII exactos \`header.payload\`; no debe volver a serializar esos segmentos antes de verificar.

El \`kid\` actual se calcula como los primeros 16 caracteres hexadecimales de SHA-256 sobre los 32 bytes raw de la clave pública Ed25519 del emisor. Este identificador no es la huella de instalación; son dos valores diferentes.

El SDK valida emisor, producto, plataforma, instalación, claims obligatorios, fechas, plan y firma. Para el plan perpetuo \`lifetime\`, el contrato omite \`exp\`.

### 4.4. Claves

- La clave privada del emisor solo se usa en el backend/entorno administrativo.
- Nunca incluirla en APK, ejecutables de Windows, SDK, documentación pública, logs o GitHub.
- Las aplicaciones solo reciben las claves públicas confiables y sus \`kid\`.
- El script \`backend/scripts/export_public_key_for_sdk.py\` exporta los valores públicos para configurar el SDK.
- Las claves de prueba RFC 8032 y los fixtures del piloto son exclusivamente de prueba; no sirven para emitir licencias reales.

## 5. Estado real del repositorio

El repositorio ya no está únicamente en la etapa de diseñar el SDK. El paquete inicial y una aplicación piloto Flutter están incorporados.

### 5.1. Backend

El backend inicial y el panel privado se encuentran en \`backend/\`. Los componentes documentados incluyen:

- \`backend/app/main.py\`: panel y rutas del backend.
- \`backend/app/config.py\`: configuración.
- \`backend/app/crypto.py\`: criptografía/JWS.
- \`backend/app/license_service.py\`: validación de solicitudes y emisión.
- \`backend/app/audit.py\`: auditoría inicial.
- \`backend/scripts/generate_keys.py\`: generación de claves.
- \`backend/scripts/hash_password.py\`: generación de hash Argon2id.
- \`backend/scripts/export_public_key_for_sdk.py\`: exportación de clave pública para el SDK.
- \`backend/tests/\`: pruebas automatizadas.

El panel es privado y debe mantenerse local mientras se desarrolla. No publicar el panel directamente en Internet ni usarlo para emitir licencias comerciales hasta completar las medidas de seguridad pendientes.

El documento fuente registra seis pruebas iniciales aprobadas en una etapa anterior. Ese resultado es histórico: antes de considerar validado el backend tras cambios posteriores, volver a ejecutar las pruebas desde el entorno local.

### 5.2. SDK Flutter

El paquete reutilizable está en:

\`packages/license_sdk/\`

Su implementación inicial incluye:

- Identidad Ed25519 por instalación.
- Generación de solicitudes \`.req\`.
- Huella SHA-256 del DER SubjectPublicKeyInfo compatible con el backend.
- Importación de licencias \`.lic\`.
- Verificación JWS EdDSA sin conexión.
- Validación de emisor, producto, plataforma, instalación y fechas.
- Soporte de licencias perpetuas.
- Selección de claves confiables mediante \`kid\` y compatibilidad con rotación de claves.
- Almacenamiento mediante una abstracción, con \`flutter_secure_storage\` como adaptador por defecto.
- Pruebas unitarias y documentación del paquete.

Archivos importantes:

- \`packages/license_sdk/pubspec.yaml\`
- \`packages/license_sdk/lib/license_sdk.dart\`
- \`packages/license_sdk/lib/src/\`
- \`packages/license_sdk/test/\`
- \`packages/license_sdk/README.md\`

El SDK es una versión inicial de desarrollo. No debe presentarse como un paquete comercial terminado.

### 5.3. Piloto e interoperabilidad

La aplicación piloto se encuentra en:

\`examples/flutter_license_demo/\`

Permite probar el flujo de exportar solicitud, importar licencia y verificarla sin conexión. Incluye pruebas que comprueban la interoperabilidad entre el backend Python y el SDK Flutter utilizando un fixture de prueba generado desde el backend.

Archivos relevantes:

- \`examples/flutter_license_demo/lib/main.dart\`
- \`examples/flutter_license_demo/test/interoperability_test.dart\`
- \`examples/flutter_license_demo/test/fixtures/backend_license.json\`
- \`examples/flutter_license_demo/tool/generate_fixture.py\`
- \`examples/flutter_license_demo/prepare_platforms.sh\`
- \`examples/flutter_license_demo/README.md\`

El fixture utiliza material criptográfico de prueba. Nunca reutilizarlo para licencias reales.

## 6. Integración continua (GitHub Actions)

Hay dos workflows principales:

### 6.1. Validación del SDK

Archivo: \`.github/workflows/flutter-sdk.yml\`

Ejecuta \`flutter pub get\`, \`flutter analyze\` y \`flutter test\` cuando hay cambios relevantes en el paquete SDK. El workflow utiliza el canal stable, sin fijar una versión exacta.

La ejecución asociada al commit \`0a60cfe0b1e37339b6c63d51b1bd0049365d35ca\` terminó con conclusión **success**.

### 6.2. Construcción del piloto

Archivo: \`.github/workflows/license-demo.yml\`

Este workflow fija Flutter **3.38.5 stable** y utiliza una matriz de compilación:

- Ubuntu: análisis, pruebas de interoperabilidad y APK Android debug.
- Windows: análisis, pruebas de interoperabilidad y ejecutable Windows debug.

También genera el fixture desde el backend y verifica que el archivo versionado no haya cambiado inesperadamente.

La última ejecución revisada, asociada al commit \`3d4b946ec6dedab2f80aad925fdd926038a85a7f\`, terminó con conclusión **success**. Se comprobaron ambos trabajos: \`build (ubuntu-latest, apk)\` y \`build (windows-latest, windows)\`. Los pasos de análisis, pruebas de interoperabilidad y compilación terminaron correctamente en ambos trabajos.

Esto confirma que el piloto compila en los runners de CI; **no sustituye** las pruebas manuales en un teléfono Android ni en un equipo Windows real.

## 7. Versión de Flutter acordada para el entorno local

La versión de referencia para continuar las pruebas locales del proyecto será:

**Flutter 3.38.5 — stable.**

Motivo: el workflow del piloto ya está fijado en Flutter 3.38.5, por lo que mantener la misma versión local reduce diferencias entre el equipo de desarrollo y CI.

Situación del equipo Windows comunicada por el propietario:

- Git instalado: \`2.56.0.windows.2\`.
- Python instalado: \`3.12.10\`.
- \`flutter\` todavía no se reconocía desde Git Bash.
- \`adb\` todavía no se reconocía desde Git Bash.
- Se inició una descarga de Flutter 3.50.3 que no se podía cancelar por la conexión a Internet.
- La decisión final es utilizar Flutter **3.38.5** cuando sea posible instalarlo. No cancelar ni volver a descargar herramientas innecesariamente por la descarga ya iniciada.

Por ahora, no cambiar la versión de CI a 3.50.3 solo para igualar esa descarga. Cuando se pueda instalar Flutter 3.38.5, configurar su ruta en Windows y comprobar la versión desde una terminal nueva.

Comprobaciones locales pendientes:

\`\`\`bash
git --version
py -3.12 --version
flutter --version
flutter doctor -v
adb version
flutter devices
\`\`\`

Si \`flutter\` o \`adb\` no se reconocen, revisar instalación y variables \`Path\` antes de modificar código. Para ADB se necesita Android SDK Platform-Tools y su carpeta debe estar incluida en el \`Path\`.

## 8. Flujo de activación previsto

1. La aplicación crea y exporta un archivo \`.req\` para el producto y la instalación actuales.
2. El administrador abre el panel privado del backend e importa la solicitud.
3. El administrador comprueba los datos, selecciona el plan y emite la licencia.
4. El backend firma el JWS con su clave privada Ed25519 y entrega un archivo \`.lic\`.
5. El usuario importa el archivo \`.lic\` en la misma instalación.
6. El SDK valida firma, emisor, producto, plataforma, huella, claims y fechas.
7. La aplicación conserva la licencia y puede comprobarla localmente, incluso sin red.

El SDK no necesita consultar un servicio remoto para validar la licencia. La selección del archivo y su escritura en Descargas pertenecen a la aplicación anfitriona; el SDK recibe y devuelve contenido.

## 9. Limitaciones y seguridad pendiente

El sistema funciona como una base de desarrollo y pruebas, pero **no está listo para producción ni para emisión comercial**.

### 9.1. Seguridad del SDK y del dispositivo

- En Android, \`flutter_secure_storage\` 10.x usa cifrado con claves administradas por Android Keystore y requiere Android API 23 o posterior. Configurar correctamente las reglas de backup para que los datos cifrados no se restauren sin sus claves originales.
- En Windows, la versión 10.3.4 de \`flutter_secure_storage\` almacena datos cifrados en archivos; no equivale a Windows Credential Manager. La protección depende también del perfil de usuario y de sus copias de seguridad.
- La semilla de instalación se guarda cifrada y se usa para derivar la clave en memoria. No equivale a una clave privada no exportable protegida directamente por hardware.
- Un dispositivo comprometido o una aplicación modificada puede eludir controles locales. No afirmar que el sistema es invulnerable a ingeniería inversa.

### 9.2. Límites del modo offline

- Una licencia totalmente offline no recibe una revocación inmediatamente.
- La hora del dispositivo puede alterarse. La versión actual no ofrece una defensa absoluta contra retrocesos del reloj.
- Si se pierde la identidad segura por reinstalación, cambio de dispositivo o borrado del almacenamiento, normalmente se requiere emitir una licencia para la nueva huella.
- Los archivos \`.req\` no demuestran por sí solos que el solicitante sea legítimo; la decisión de emitir corresponde al administrador autenticado.

### 9.3. Tareas previas a producción

- Incorporar MFA para administradores, preferiblemente TOTP o WebAuthn.
- Limitar intentos de inicio de sesión y proteger contra fuerza bruta.
- Completar protección de sesiones, cookies, CSRF y HTTPS.
- Migrar la clave privada a KMS/HSM o gestor seguro de secretos.
- Fortalecer auditoría de operaciones administrativas y emisión.
- Definir copias de seguridad y recuperación.
- Revisar dependencias, permisos, despliegue y configuración de producción.
- Probar reloj, reinstalación, backup/restore, corrupción de archivos, rotación y pérdida de identidad.

## 10. Próximos pasos

El siguiente trabajo debe centrarse en validar el flujo de punta a punta, no en crear un segundo mecanismo de licencias.

1. Completar la preparación del entorno Windows con Flutter 3.38.5 stable y Android SDK/ADB.
2. Ejecutar \`flutter pub get\`, \`flutter analyze\` y \`flutter test\` en \`packages/license_sdk/\`.
3. Preparar y ejecutar el piloto con un dispositivo Android conectado.
4. Generar desde el piloto una solicitud \`.req\`, emitir desde el backend una licencia real de prueba usando claves propias y comprobar su importación.
5. Repetir la importación y validación en modo avión y después de cerrar/reabrir la aplicación.
6. Repetir la prueba nativa en Windows.
7. Documentar cualquier diferencia entre CI, backend y SDK y añadir pruebas para corregirla.

No usar los vectores ni las claves de prueba del repositorio para licencias reales.

## 11. Procedimiento local del backend

Los comandos de referencia para Windows con Python 3.12 y Git Bash son:

\`\`\`bash
cd backend
py -3.12 -m venv .venv
.venv/Scripts/python.exe -m pip install -r requirements.txt
.venv/Scripts/python.exe scripts/generate_keys.py --out-dir ./keys
.venv/Scripts/python.exe scripts/hash_password.py
cp .env.example .env
notepad .env
\`\`\`

Configurar \`.env\` usando \`.env.example\` como guía. El secreto de sesión debe generarse localmente. La generación de claves solicita una contraseña para cifrar la clave privada.

Después de configurar las rutas y variables necesarias:

\`\`\`bash
.venv/Scripts/python.exe scripts/export_public_key_for_sdk.py
.venv/Scripts/python.exe -m uvicorn app.main:app --reload
\`\`\`

El panel se abre localmente en \`http://127.0.0.1:8000/login\`.

**No enviar ni pegar en el chat** el contenido completo de \`.env\`, contraseñas, semillas privadas, claves privadas ni la carpeta \`keys/\`. Los valores \`kid\` y clave pública Base64URL son datos públicos.

Mantener Uvicorn ejecutándose en una terminal y utilizar otra terminal Git Bash para los comandos Flutter.

## 12. Reglas para continuar el desarrollo

1. Trabajar únicamente en \`MomoSad26/LicenseManager\`, rama \`main\`.
2. Revisar el código y la documentación antes de modificar.
3. Distinguir lo implementado de lo que solo está descrito como objetivo.
4. No sobrescribir funciones existentes sin justificar el cambio.
5. Mantener un único contrato entre backend y SDK.
6. No introducir claves privadas en cliente, SDK, logs o GitHub.
7. Añadir pruebas automatizadas para toda función nueva o cambio de contrato.
8. Ejecutar realmente las pruebas antes de afirmar que pasaron.
9. Actualizar este documento y la documentación técnica cuando cambie el estado del proyecto.
10. Mantener el ZIP original y los fixtures de prueba como recursos de referencia; nunca tratarlos como claves de producción.
11. No declarar el proyecto listo para producción mientras falten los controles de seguridad.
12. Para el desarrollo local, seguir la decisión acordada de Flutter 3.38.5 stable.

## 13. Documentación de referencia

- \`README.md\`: inicio del proyecto y panorama general.
- \`docs/architecture.md\`: arquitectura.
- \`docs/license-format.md\`: contrato exacto de \`.req\` y \`.lic\`.
- \`docs/sdk-flutter.md\`: integración y contrato del SDK.
- \`docs/security.md\`: riesgos y controles pendientes.
- \`packages/license_sdk/README.md\`: uso del paquete.
- \`examples/flutter_license_demo/README.md\`: piloto y pruebas manuales.
- \`.github/workflows/flutter-sdk.yml\`: análisis y pruebas del SDK.
- \`.github/workflows/license-demo.yml\`: interoperabilidad y compilaciones Android/Windows.

---

**Estado de continuidad:** el backend inicial, el SDK Flutter y el piloto de integración están en el repositorio. Los workflows del SDK y del piloto se han observado exitosos en las ejecuciones indicadas. La prioridad inmediata es preparar el entorno local con Flutter 3.38.5 y probar el flujo de activación real en Android y Windows.