# Instrucciones para agentes

Antes de modificar el proyecto, lee [las políticas de seguridad](docs/security-policies.md), [el contexto](docs/CONTEXTO_PROYECTO.md), [el contrato](docs/license-format.md) y [los límites de seguridad](docs/security.md).

## Políticas obligatorias

- Una licencia se vincula a una sola identidad de instalación. Los cambios requieren aprobación manual del administrador y registro histórico.
- Toda renovación requiere aprobación manual y una nueva licencia firmada. Evita emisiones duplicadas.
- Ante manipulación confirmada del reloj, bloquea funciones protegidas, conserva identidad y licencia y registra el incidente.
- Respeta la validación offline y documenta sus límites. No prometas revocación inmediata sin sincronización.
- Conserva el contrato Ed25519/JWS y protege las claves privadas del emisor.
- Las políticas describen objetivos pendientes de implementación. Comprueba el código actual y añade pruebas automatizadas para cada cambio.

## Desarrollo

Sigue la hoja de ruta por etapas del documento de políticas. Preserva los datos existentes en las migraciones. Actualiza documentación y ejecuta las pruebas pertinentes antes de declarar completado un cambio.
