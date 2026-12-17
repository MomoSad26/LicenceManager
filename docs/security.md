# Seguridad y riesgos

## Secretos y claves

- La clave privada Ed25519 solo existe en el entorno emisor. No incluirla en APK, instaladores, SDK, repositorios, logs ni copias de base de datos sin cifrar.
- Generar la clave con CSPRNG y cifrar el archivo privado con una contraseña fuerte. En producción, preferir KMS/HSM o un gestor de secretos y restringir su acceso al servicio emisor.
- La clave pública se puede incluir en las aplicaciones. Mantener un mapa `kid -> public key` para rotación.
- Antes de rotar, distribuir una versión de la app que confíe en la clave nueva, mantener la anterior mientras existan licencias firmadas con ella y retirar la anterior solo tras una política de migración.

## Panel web

- Sin registro público. Crear administradores por operación controlada.
- HTTPS obligatorio en producción; cookie `Secure`, `HttpOnly`, `SameSite=Strict`.
- Argon2id para contraseñas; MFA TOTP/WebAuthn como requisito antes de producción.
- CSRF en formularios, limitación de intentos de inicio de sesión, mensajes de error genéricos y expiración de sesión.
- Separar roles si se incorporan empleados; limitar quién puede firmar.
- Auditar emisión, renovación, revocación y cambio de producto/plan, sin registrar claves privadas ni contraseñas.

## Activación offline: límites

- Una licencia totalmente offline no puede enterarse inmediatamente de una revocación hecha en el panel.
- La hora del dispositivo puede alterarse. El SDK puede guardar una marca de último tiempo válido en almacenamiento protegido y detectar retrocesos, pero una app modificada puede eludir controles locales.
- Una identidad de instalación basada en claves puede dificultar la copia a otro equipo, pero no hace invulnerable a una app modificada ni a un dispositivo comprometido.
- Un archivo `.req` no es prueba de identidad por sí solo; la decisión final de emitir es del administrador autenticado.

## Antes de producción

- [ ] Configurar PostgreSQL y copias cifradas.
- [ ] Desplegar detrás de HTTPS y firewall.
- [ ] Activar MFA (TOTP o WebAuthn) y rate limiting.
- [ ] Mover la clave privada a KMS/HSM/secret manager.
- [ ] Implementar auditoría inmutable y retención.
- [ ] Definir proceso de recuperación y rotación de claves.
- [ ] Revisar CSRF, sesiones, cabeceras, dependencias y permisos.
- [ ] Probar SDK en Android/Windows, cambio de reloj, reinstalación, backup/restore, licencia manipulada y clave desconocida.
- [ ] Realizar revisión de seguridad antes de emitir licencias comerciales.
