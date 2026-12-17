# Contrato de archivos .req y .lic

Versión inicial: 1. Los nombres de campos y las reglas deben mantenerse idénticos en el panel y en todos los SDK.

## Solicitud de activación (.req)

Archivo JSON legible, no secreto. Ejemplo con valores ficticios:

~~~json
{
  "format": "LM-REQUEST",
  "version": 1,
  "request_id": "7f9b2b8a-94a0-4c98-a7e7-1b69f0d13a1a",
  "product_id": "com.example.inventory",
  "platform": "android",
  "device_key_thumbprint": "<64 caracteres hex SHA-256>",
  "device_label": "Pixel de prueba",
  "created_at": "2026-12-17T12:00:00Z"
}
~~~

device_key_thumbprint es SHA-256 sobre la representación DER SubjectPublicKeyInfo de la clave pública que creó el SDK. Para Ed25519, el DER se construye concatenando el prefijo hexadecimal 302a300506032b6570032100 con los 32 bytes raw de la clave pública. El resultado SHA-256 se codifica como 64 caracteres hexadecimales minúsculos. No es SHA-256 de los 32 bytes raw directamente. La clave privada no sale del dispositivo.

## Licencia (.lic)

Contenido: JWS Compact Serialization en UTF-8 (tres segmentos separados por puntos). La cabecera protegida usa alg=EdDSA, typ=LM-LICENSE y kid.

Cabecera decodificada de ejemplo:

~~~json
{"alg":"EdDSA","typ":"LM-LICENSE","kid":"<id-clave>"}
~~~

kid se calcula como los primeros 16 caracteres hexadecimales de SHA-256 sobre los 32 bytes raw de la clave pública Ed25519 del emisor. Es distinto de device_key_thumbprint: el primero identifica la clave de firma; el segundo identifica la instalación.

Payload de ejemplo (solo ilustrativo):

~~~json
{
  "iss": "https://licenses.example.com",
  "aud": "com.example.inventory",
  "sub": "lic_0194f0e9",
  "jti": "lic_0194f0e9",
  "ver": 1,
  "customer_ref": "CUST-0012",
  "device_key_thumbprint": "<64 caracteres hex SHA-256>",
  "platform": "android",
  "plan": "6m",
  "iat": 1797508800,
  "nbf": 1797508800,
  "exp": 1813233600,
  "features": ["core", "reports"]
}
~~~

Para lifetime, plan será lifetime y exp se omite. El SDK acepta ausencia de exp solo si plan == lifetime y iss, aud, firma y todos los demás claims son correctos.

## Validación obligatoria del SDK

1. Limitar el tamaño del archivo y parsear exactamente tres segmentos JWS.
2. Decodificar la cabecera protegida y aceptar únicamente alg=EdDSA, typ=LM-LICENSE y un kid presente en el conjunto de claves confiables.
3. Verificar la firma sobre los bytes exactos header.payload usando la clave pública asociada al kid.
4. Parsear payload y validar iss, aud, ver, sub, jti, customer_ref, platform, plan, iat, nbf y features.
5. Comparar el thumbprint del archivo con el thumbprint de la clave pública de instalación local.
6. Validar nbf y exp contra UTC; rechazar fechas inválidas o ausentes fuera del caso perpetuo.
7. No habilitar funciones hasta completar todas las comprobaciones.

No se deben aceptar algoritmos alternativos (none, HMAC, RSA, etc.) por negociación del archivo. El SDK fija Ed25519 y las claves públicas confiables por configuración de la aplicación. La implementación y el contrato de integración se detallan en docs/sdk-flutter.md.
