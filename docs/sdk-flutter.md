# SDK Flutter — contrato e integración

Este documento acompaña a packages/license_sdk y mantiene un único contrato con el backend.

## Responsabilidades

El backend conserva la autoridad de emisión y la clave privada Ed25519. El SDK solo incorpora claves públicas de confianza, genera una identidad criptográfica por instalación y verifica el JWS recibido. No hay endpoints de activación, heartbeats ni llamadas de Internet desde el SDK.

## Configuración de las claves confiables

Después de configurar LICENSE_PUBLIC_KEY_PATH en el entorno backend, ejecuta desde la carpeta backend:

~~~bash
python scripts/export_public_key_for_sdk.py
~~~

El script exporta únicamente kid y la clave pública raw en Base64URL sin relleno. No lee ni revela la clave privada. En la app, registra ambos valores en trustedPublicKeys. El kid coincide con los 16 primeros caracteres hex de SHA-256 de los 32 bytes raw de la clave pública.

Para rotación, añade la nueva pareja kid/clave pública al mapa y conserva las antiguas durante el periodo de compatibilidad de las licencias ya emitidas. El archivo .lic selecciona la clave mediante kid.

## Identidad de instalación y huella

El SDK genera una semilla aleatoria de 32 bytes con un generador criptográfico, la persiste mediante LicenseKeyValueStorage (por defecto flutter_secure_storage) y deriva el par Ed25519 mediante RFC 8032.

La clave pública raw tiene 32 bytes. Para que coincida exactamente con el backend, la huella se calcula así:

1. Construir SubjectPublicKeyInfo DER: prefijo hexadecimal 302a300506032b6570032100 seguido de los 32 bytes raw de la clave pública.
2. Calcular SHA-256 de todos esos bytes DER.
3. Convertir el resultado a 64 caracteres hexadecimales minúsculos.

No confundir esta huella con SHA-256 de la clave pública raw. El backend espera SHA-256 del DER SubjectPublicKeyInfo.

## Solicitud .req

El SDK genera JSON UTF-8 con format=LM-REQUEST, version=1, UUID v4, product ID, plataforma, huella, etiqueta de instalación y fecha UTC. El operador entrega el archivo al panel. El archivo no contiene la semilla ni la clave privada.

## Licencia .lic

El backend crea JWS Compact con header exacto alg=EdDSA, typ=LM-LICENSE, kid. La verificación se realiza sobre los bytes ASCII exactos header.payload. Después de validar la firma, el SDK comprueba emisor, producto, plataforma, instalación, versión, ID de licencia, cliente, plan, fechas y features. Nunca se decodifica y vuelve a serializar el header/payload antes de verificar la firma.

## Almacenamiento por plataforma y límites conocidos

- Android: flutter_secure_storage 10.x usa cifrado con claves gestionadas por Android Keystore y requiere Android API 23 o posterior. La app debe excluir de backup los datos cifrados que no puedan restaurarse sin las claves originales.
- Windows: flutter_secure_storage 10.3.4 persiste datos cifrados en archivos, no en Windows Credential Manager. La protección depende también de la seguridad del perfil de usuario y las copias de seguridad del equipo.
- La semilla privada se conserva cifrada y se usa para derivar la clave en memoria. No es una clave Ed25519 no exportable por hardware; la vinculación a la instalación es una protección inicial, no una defensa absoluta.
- No se realiza revocación instantánea offline. Un archivo firmado sigue siendo verificable mientras no haya expirado, aunque se revoque administrativamente en el panel.
- El reloj local puede manipularse. Esta versión no presenta una defensa fuerte contra retrocesos de reloj; debe diseñarse antes de ofrecer licencias temporales como protección inviolable.
- Cambiar de dispositivo, reinstalar sin conservar el almacén seguro o restablecer la identidad requiere emitir una nueva licencia para la nueva huella.

## Checklist previo a publicación

- [ ] Ejecutar flutter pub get, flutter analyze y flutter test.
- [ ] Ejecutar pruebas de importación real de licencias emitidas por el backend.
- [ ] Probar Android API 23+ con backup/autorestore deshabilitado o reglas de exclusión correctas.
- [ ] Probar Windows 10+ con usuario estándar y revisar los archivos cifrados del almacenamiento.
- [ ] Verificar rotación con dos kid configurados y licencias firmadas por ambas claves.
- [ ] Probar corrupción, clave desconocida, producto/plataforma/dispositivo incorrectos, licencia vencida y lifetime.
- [ ] Definir UX de renovación, reinstalación y recuperación de identidad.
- [ ] Completar revisión de seguridad y documentación de despliegue del backend.
