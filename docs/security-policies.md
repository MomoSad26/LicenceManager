# **Diseño de políticas de seguridad para LicenseManager**

Vamos a convertir tus tres decisiones en reglas oficiales del sistema. La idea es que **ningún usuario pueda renovar, trasladar o recuperar una licencia por su cuenta**: las decisiones que afecten a la autorización deben pasar por tu panel administrativo.

Las políticas elegidas quedan así:

1. **Manipulación del reloj:** advertir al usuario y bloquear las funciones protegidas cuando se confirme una manipulación.
2. **Dispositivos:** una licencia solo puede estar vinculada a un dispositivo. Cualquier cambio requiere tu autorización.
3. **Renovaciones:** todas las renovaciones requieren aprobación manual, incluso si el dispositivo sigue siendo el mismo.

Hay una distinción fundamental: el panel puede controlar las nuevas emisiones, pero la aplicación funciona sin conexión. Por tanto, el bloqueo por vencimiento o por manipulación debe poder aplicarse localmente; una revocación realizada desde el panel no puede llegar instantáneamente a un teléfono desconectado.

## **1. Política A: detección de manipulación de fecha y hora**

**Objetivo:** que retrasar el reloj del teléfono no prolongue la licencia.

### **Funcionamiento propuesto**

El SDK tendrá un componente nuevo llamado `ClockIntegrityService`.

Cada vez que se compruebe la licencia:

1. Obtiene la fecha y hora actual del dispositivo en UTC.
2. Recupera la última hora válida registrada.
3. Compara ambas fechas.
4. Si la hora actual retrocede más allá de una tolerancia técnica, registra una anomalía.
5. Si se confirma la manipulación, bloquea las funciones protegidas y muestra una advertencia.

La comparación debe hacerse en UTC. Cambiar de zona horaria no debe afectar la vigencia de la licencia.

### **Estados de seguridad del reloj**

| Estado                  | Comportamiento                                                                        |
| ----------------------- | ------------------------------------------------------------------------------------- |
| Normal                  | La aplicación funciona normalmente.                                                   |
| Sospechoso              | Se detecta un retroceso y se muestra una advertencia.                                 |
| Manipulación confirmada | Se bloquean las funciones protegidas.                                                 |
| Revisión pendiente      | Se requiere corregir la hora o solicitar asistencia para recuperar el funcionamiento. |

Recomiendo una tolerancia inicial de cinco minutos para evitar falsos positivos por pequeñas diferencias del reloj. Debe poder ajustarse durante las pruebas.

### **Mensajes que verá el usuario**

**Advertencia de fecha y hora**

Se detectó una posible modificación de la fecha u hora del dispositivo. Comprueba que la fecha, hora y zona horaria sean correctas.

**Funciones temporalmente bloqueadas**

Se confirmó una alteración del reloj del dispositivo. Las funciones protegidas permanecerán bloqueadas hasta que se revise el estado de la licencia.

### **¿Qué funciones se bloquearán?**

Mi propuesta es bloquear las funciones principales del producto, pero conservar:

- Pantalla de información de la licencia.
- Identificador de cliente y producto.
- Instrucciones para solicitar ayuda.
- Exportación de un archivo de diagnóstico, sin secretos ni claves privadas.

Así el usuario no pierde el acceso a la información necesaria para resolver el problema.

**Limitación técnica importante:** el almacenamiento seguro puede conservar la última hora observada, pero no es un reloj infalible. Si el usuario borra los datos y pierde la identidad, también podría perder el registro temporal. La nueva identidad deberá pasar por autorización manual. Además, el SDK actual usa `DateTime.now()` y no tiene todavía un detector de manipulación del reloj.

## **2. Política B: una licencia, un dispositivo**

**Objetivo:** una licencia solo puede pertenecer a una identidad de instalación durante su ciclo de vida.

La huella `device_key_thumbprint` será el vínculo criptográfico entre licencia e instalación.

### **Reglas**

1. La primera solicitud autorizada establece la identidad vinculada.
2. La licencia se emite para esa huella.
3. La misma licencia no se puede utilizar en otra instalación.
4. Borrar datos, reinstalar o restablecer el teléfono no concede una nueva activación.
5. Una solicitud con una huella diferente para el mismo cliente y producto queda pendiente de revisión.
6. Solo tú puedes aprobar el cambio.
7. La huella anterior se conserva en el historial, aunque se sustituya el dispositivo.

### **Ejemplo del proceso de cambio**

1. **Cliente utiliza su primer teléfono.**

   La licencia queda vinculada a la huella `A8F2...91C4`.
2. **El cliente cambia de teléfono.**

   La nueva instalación genera otra solicitud `.req` con una huella distinta.
3. **El panel detecta el cambio.**

   La solicitud se marca como `CAMBIO_DE_DISPOSITIVO_PENDIENTE`. No se emite automáticamente otra licencia.
4. **Tú revisas la solicitud.**

   Puedes aprobarla o rechazarla y registrar el motivo.
5. **Si la apruebas, se emite una nueva licencia.**

   La licencia anterior queda registrada como reemplazada y la nueva se vincula a la huella autorizada.

Recomiendo que aprobar un cambio de dispositivo también invalide administrativamente la licencia anterior para futuras emisiones. Sin embargo, recuerda que no puede desactivarse instantáneamente en un dispositivo antiguo que permanece desconectado y conserva una licencia válida.

## **3. Política C: renovaciones siempre manuales**

**Objetivo:** que ninguna licencia se extienda automáticamente.

### **Reglas de renovación**

- El usuario no puede ampliar su vencimiento modificando la fecha del dispositivo.
- La aplicación no genera licencias nuevas por sí sola.
- Una solicitud de renovación no equivale a una renovación aprobada.
- Tú seleccionas el nuevo plan y autorizas la emisión.
- Toda renovación produce una nueva licencia firmada y un registro de auditoría.
- La renovación debe conservar la misma huella, salvo que también se haya aprobado un cambio de dispositivo.

### **Ejemplo**

**Historial de licencias de un cliente**

**Licencia LM-001**

Vencida

10/01/2026 – 10/07/2026

Plan: 6 meses.

**Solicitud de renovación**

Pendiente

El cliente solicita otros seis meses.

**Licencia LM-002**

Emitida

Plan: 6 meses.

Nueva licencia autorizada por el administrador.

### **¿Qué ocurre si renueva antes del vencimiento?**

Recomiendo permitir que el administrador emita la renovación anticipadamente, pero que el nuevo período comience al terminar la licencia vigente. Así el cliente no pierde los días que ya pagó.

Para hacerlo correctamente, habrá que ampliar el SDK: actualmente el importador rechaza licencias cuya fecha `nbf` todavía no ha llegado. Necesitaremos admitir una licencia de renovación pendiente y activarla cuando corresponda, sin habilitarla antes de tiempo.

Para licencias `lifetime`, no existe renovación por vencimiento. Cualquier sustitución o cambio de dispositivo seguirá necesitando autorización manual.

## **4. Cambios necesarios en la arquitectura actual**

He revisado la estructura del repositorio `MomoSad26/LicenseManager`, especialmente el backend, el registro de emisiones y el SDK Flutter.

El proyecto ya tiene una buena base criptográfica, pero todavía faltan controles para aplicar estas políticas.

Estos son los cambios que recomiendo:

| Componente              | Cambio necesario                                                               |
| ----------------------- | ------------------------------------------------------------------------------ |
| `LicenseVerifier`       | Incorporar comprobaciones de integridad temporal y estados de licencia.        |
| `DeviceIdentityService` | Reforzar la conservación y recuperación de la identidad.                       |
| `LicenseStorage`        | Persistir el último tiempo válido y el estado de seguridad.                    |
| `LicenseImporter`       | Admitir renovaciones futuras pendientes y rechazar identidades no autorizadas. |
| `license_service.py`    | Comprobar historial, cliente, producto y huella antes de emitir.               |
| `audit.py`              | Ampliar el historial de solicitudes, dispositivos y autorizaciones.            |
| Panel web               | Añadir revisión y aprobación de renovaciones y cambios de dispositivo.         |

### **Una carencia importante en la base de datos actual**

Actualmente `issued_licenses` registra las licencias emitidas, pero el esquema inicial no tiene una estructura completa para administrar:

- Huellas de dispositivos autorizados.
- Historial de solicitudes `.req`.
- Solicitudes de cambio de dispositivo.
- Solicitudes de renovación.
- Decisiones del administrador.
- Incidentes de manipulación del reloj.

El backend también tiene una ruta de emisión que permite emitir directamente después de cargar una solicitud válida. Antes de aplicar la nueva política, debemos incorporar las comprobaciones administrativas y evitar que una solicitud repetida genere emisiones no autorizadas.

No recomiendo solucionar esto solamente agregando condiciones en la pantalla. Las reglas deben aplicarse en el backend, en la base de datos y en el SDK.

## **5. Estados oficiales del sistema**

Propongo utilizar estos estados para que el panel pueda mostrar claramente qué sucede con cada cliente y licencia.

**Estado de la licencia:**

| Estado                  | Significado                      |
| ----------------------- | -------------------------------- |
| `issued`                | Emitida y vigente.               |
| `expired`               | Vencida.                         |
| `pending_renewal`       | Renovación solicitada.           |
| `superseded`            | Reemplazada por otra licencia.   |
| `revoked`               | Revocada administrativamente.    |
| `pending_device_change` | Cambio de dispositivo pendiente. |

**Estado de una solicitud:**

| Estado           | Significado                    |
| ---------------- | ------------------------------ |
| `new`            | Solicitud recibida.            |
| `duplicate`      | Solicitud repetida.            |
| `pending_review` | Requiere revisión.             |
| `approved`       | Aprobada por el administrador. |
| `rejected`       | Rechazada.                     |
| `issued`         | Ya produjo una licencia.       |

Estos estados deben conservar el historial de cambios. No debemos sobrescribir una licencia antigua como si nunca hubiera existido.

## **6. Estructura propuesta de la base de datos**

Recomiendo separar la información en estas tablas:

**customers**

Información de clientes.

**products**

Aplicaciones y políticas de cada producto.

**activation_requests**

Solicitudes `.req`, huellas y estado de revisión.

**devices**

Dispositivos vinculados a cada cliente y producto, con su historial.

**issued_licenses**

Licencias emitidas, fechas, huellas, estados y hashes.

**renewal_requests**

Solicitudes de renovación y decisiones administrativas.

**security_events**

Retrocesos de reloj, intentos de reutilización y anomalías.

**audit_log**

Registro de todas las operaciones administrativas.

La relación fundamental será:

```

erDiagram
    CUSTOMERS ||--o{ DEVICES : owns
    CUSTOMERS ||--o{ ISSUED_LICENSES : receives
    PRODUCTS ||--o{ ISSUED_LICENSES : defines
    DEVICES ||--o{ ISSUED_LICENSES : binds
    CUSTOMERS ||--o{ ACTIVATION_REQUESTS : submits
    ACTIVATION_REQUESTS ||--o| ISSUED_LICENSES : authorizes
    ISSUED_LICENSES ||--o{ RENEWAL_REQUESTS : renews
    DEVICES ||--o{ SECURITY_EVENTS : reports
    CUSTOMERS ||--o{ AUDIT_LOG : records

```

En esta estructura, una licencia puede tener varias emisiones históricas a lo largo del tiempo, pero solo un dispositivo autorizado para cada emisión.

## **7. Pruebas obligatorias antes de dar por terminada la implementación**

Quiero que cada regla tenga pruebas automatizadas.

| Prueba                                      | Resultado esperado                                                             |
| ------------------------------------------- | ------------------------------------------------------------------------------ |
| Licencia vigente y reloj correcto           | Aceptada.                                                                      |
| Licencia vencida                            | Rechazada.                                                                     |
| Reloj retrasado por debajo de la tolerancia | No se confirma manipulación.                                                   |
| Reloj retrasado más allá de la tolerancia   | Se genera advertencia.                                                         |
| Retroceso confirmado                        | Se bloquean funciones protegidas.                                              |
| Cambio de zona horaria                      | No altera la vigencia.                                                         |
| Borrado de datos                            | Nueva identidad; licencia antigua rechazada.                                   |
| Reinstalación                               | Nueva identidad sujeta a autorización.                                         |
| Licencia copiada a otro teléfono            | Rechazada.                                                                     |
| Solicitud de dispositivo diferente          | Revisión manual.                                                               |
| Cambio aprobado                             | Nueva licencia vinculada al nuevo dispositivo.                                 |
| Renovación no aprobada                      | No se emite otra licencia.                                                     |
| Renovación aprobada                         | Se emite una nueva licencia firmada.                                           |
| Solicitud duplicada                         | No genera otra emisión automáticamente.                                        |
| Restauración de una copia antigua           | No debe permitir recuperar una licencia reemplazada sin controles adicionales. |

## **8. Orden recomendado de desarrollo**

No implementaría todo de golpe. Lo dividiría en cinco actualizaciones para poder probar cada parte.

1. **Actualización 1 — Base de datos e historial**
   - Migrar SQLite sin perder las licencias existentes.
   - Registrar solicitudes y huellas.
   - Crear historial de dispositivos.
   - Incorporar estados y auditoría.
2. **Actualización 2 — Control de dispositivos**
   - Una licencia por dispositivo.
   - Detectar solicitudes de otra identidad.
   - Revisión manual.
   - Aprobar o rechazar cambios.
3. **Actualización 3 — Renovaciones manuales**
   - Solicitudes de renovación.
   - Aprobación administrativa.
   - Nueva licencia firmada.
   - Conservación del período restante mediante renovación programada.
4. **Actualización 4 — Protección del reloj**
   - Nuevo `ClockIntegrityService`.
   - Registro protegido del último tiempo observado.
   - Detección de retrocesos.
   - Advertencias y bloqueo de funciones protegidas.
5. **Actualización 5 — Pruebas y endurecimiento**
   - Pruebas Android y Windows.
   - Pruebas de borrado de datos y reinstalación.
   - Pruebas de restauración de copias.
   - Pruebas de manipulación temporal.
   - Revisión de seguridad antes de utilizar el sistema comercialmente.

## **9. Una decisión adicional que recomiendo dejar establecida**

Cuando el sistema detecte una manipulación confirmada del reloj, propongo que **no borre la licencia ni la identidad del dispositivo**.

Debe conservarlas y registrar el incidente. De esa manera, retrasar el reloj no puede convertirse en una excusa para generar una identidad nueva y empezar de cero.

También recomiendo que el administrador tenga una acción llamada **Restablecer estado de seguridad**, que solo pueda utilizar después de revisar el caso. Esa acción no debe renovar la licencia ni cambiar el dispositivo automáticamente.

**Mi recomendación final:** primero implementemos la Actualización 1, porque las demás dependen de que exista un historial confiable. Después avanzaremos con las otras cuatro, manteniendo el contrato criptográfico Ed25519/JWS existente y evitando romper la compatibilidad del SDK.

Este documento define la política y la hoja de ruta. La implementación debe verificarse en el código y las pruebas.