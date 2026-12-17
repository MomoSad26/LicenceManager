# Arquitectura propuesta

## Requisitos y límites

1. Un panel web privado, sin registro público.
2. El propietario administra varios productos desde el mismo panel.
3. Las aplicaciones cliente activan importando archivos, sin consultar el servidor de licencias.
4. Una licencia no debe poder editarse sin invalidar su firma.
5. La licencia debe estar ligada a un producto y una instalación.
6. Deben existir planes temporales y perpetuos.

El panel sí necesita internet para que el administrador acceda a él. La activación y validación dentro de las aplicaciones no necesitan internet.

## Componentes

### Panel emisor

- Autenticación administrativa, Argon2id, sesión segura y protección CSRF.
- Catálogo de productos y clientes.
- Importación de solicitudes `.req`.
- Selección de plan/periodo y emisión de `.lic`.
- Historial auditable: quién, cuándo, producto, cliente, dispositivo, plan y vencimiento.
- Revocación administrativa para bloquear futuras emisiones y renovaciones.

### Servicio de firma

- Firma JWS Ed25519.
- Clave privada guardada en secreto del servidor o KMS/HSM en producción.
- Claves identificadas por `kid`; el SDK cliente incluye un conjunto de claves públicas confiables para permitir rotación.
- Nunca se entrega la clave privada al cliente ni se guarda en el repositorio.

### SDK cliente

- Genera una identidad criptográfica por instalación.
- Exporta solo la clave pública dentro de la solicitud `.req`.
- Guarda la clave privada en el almacén seguro del sistema operativo.
- Importa y valida `.lic` completamente offline.
- Comprueba algoritmo, firma, emisor, producto, plataforma, fechas, versión y huella de instalación.
- Si falta un claim, la firma falla o la clave pública no está reconocida, rechaza la licencia.

## Flujo de activación por archivo

```mermaid
flowchart TD
  A[Primera ejecución de la app] --> B[Crear par de claves de instalación]
  B --> C[Guardar clave privada en almacenamiento seguro]
  C --> D[Crear archivo .req con clave pública y producto]
  D --> E[Usuario entrega .req al propietario]
  E --> F[Panel privado: cargar solicitud]
  F --> G[Seleccionar cliente y plan]
  G --> H[Servicio firma payload Ed25519]
  H --> I[Descargar archivo .lic]
  I --> J[Usuario importa .lic en la app]
  J --> K[Verificar JWS con clave pública del emisor]
  K --> L{Firma, producto, fecha y dispositivo válidos?}
  L -->|Sí| M[Guardar licencia y habilitar funciones]
  L -->|No| N[Rechazar y explicar motivo]
```

## Decisión sobre identidad del dispositivo

No usar IMEI ni número de serie físico. El SDK generará una clave por instalación. La solicitud comparte una huella de la clave pública, no la clave privada. La app compara la huella incluida en la licencia con su clave pública local. En Android debe usarse Android Keystore cuando el algoritmo elegido esté disponible; en Windows, CNG/DPAPI o un almacén equivalente. Cada SDK será responsable de la implementación específica de plataforma.

La vinculación a una instalación no garantiza resistencia absoluta a una app modificada, dispositivo rooteado o copia completa del estado privado. El grado de protección depende del almacén seguro y del modelo de amenaza de cada plataforma.

## Planes iniciales

| Código | Duración |
|---|---|
| `60d` | 60 días exactos |
| `120d` | 120 días exactos |
| `6m` | 6 meses calendario |
| `1y` | 1 año calendario |
| `lifetime` | Sin `exp`; licencia perpetua |

El backend calcula `iat`, `nbf` y `exp` en UTC. `6m` y `1y` usan aritmética de calendario y no equivalen a 180/365 días.

## Componentes de datos

- Product: `product_id`, nombre, plataformas permitidas, estado, políticas.
- Customer: `customer_id`, nombre o referencia, email opcional, notas.
- ActivationRequest: `request_id`, producto, plataforma, thumbprint de clave pública, etiqueta de dispositivo, fecha.
- License: `license_id`, cliente, producto, thumbprint, plan, fechas, `kid`, estado, hash del archivo emitido.
- SigningKey: `kid`, clave pública, fecha de activación/retirada. La clave privada reside fuera de la base de datos o cifrada en un gestor de secretos.
- AdminUser: usuario, hash Argon2id, MFA, estado.

## Fases

1. **Fundación (actual):** contrato de licencia, criptografía, panel privado inicial y pruebas.
2. **Gestión:** CRUD de productos/clientes, historial, búsqueda, renovación y revocación administrativa.
3. **SDK Flutter/Android/Windows:** generador `.req`, importador `.lic`, almacenamiento seguro y validación offline.
4. **Endurecimiento y publicación:** PostgreSQL, despliegue HTTPS, MFA, copias, registros y revisión de seguridad.

