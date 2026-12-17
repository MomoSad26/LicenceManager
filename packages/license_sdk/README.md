# license_sdk

SDK Flutter del proyecto LicenceManager. Genera solicitudes .req, importa archivos .lic y valida licencias sin conexión a Internet.

> Versión inicial de desarrollo. No publicar todavía como paquete comercial: debe pasar CI y pruebas reales en Android y Windows dentro de las aplicaciones consumidoras.

## Requisitos y plataformas

- Dart 3.4+ y Flutter 3.24+.
- Android y Windows son las plataformas objetivo iniciales.
- El diseño admite los identificadores de plataforma android, windows, ios, macos y linux, pero solo Android y Windows forman parte de la primera validación de producto.
- Dependencias principales: cryptography para Ed25519/SHA-256 y flutter_secure_storage como almacén cifrado por plataforma.

## Instalación local en una aplicación

Desde la aplicación Flutter, añade una dependencia por ruta:

~~~yaml
dependencies:
  license_sdk:
    path: ../LicenceManager/packages/license_sdk
~~~

Ajusta la ruta relativa según la ubicación de ambos proyectos y ejecuta:

~~~bash
flutter pub get
~~~

## Preparar las claves públicas confiables

Configura el backend con la clave pública PEM correspondiente a la clave privada que utiliza para emitir licencias. Desde la carpeta backend, ejecuta:

~~~bash
python scripts/export_public_key_for_sdk.py
~~~

El comando devuelve un JSON con kid y public_key_base64url. Ambos datos son públicos y se copian a la configuración de la aplicación. El comando no abre ni imprime la clave privada. Si se rota la clave de emisión, conserva las claves públicas antiguas mientras existan licencias firmadas con ellas y añade el nuevo par kid/clave pública al mapa del SDK.

El backend emite kid como los primeros 16 caracteres hexadecimales de SHA-256 sobre los 32 bytes de la clave pública Ed25519 en formato raw. El valor configurado en trustedPublicKeys es esa clave pública raw codificada en Base64URL sin = de relleno.

## Configuración

Ejemplo basado en un vector público de prueba de RFC 8032. No lo uses para emitir licencias comerciales:

~~~dart
import 'package:license_sdk/license_sdk.dart';

final licenseManager = LicenseManager(
  productId: 'com.example.inventory',
  issuerId: 'https://licenses.example.com',
  platform: 'android', // o 'windows'
  trustedPublicKeys: {
    '21fe31dfa154a261': '11qYAYKxCrfVS_7TyWQHOg7hcvPapiMlrwIaaPcHURo',
  },
);
~~~

En una aplicación real, sustituye el kid y la clave pública por los valores obtenidos del comando de exportación. Nunca incluyas la clave privada de emisión en una aplicación.

## Flujo de activación offline

1. Genera la solicitud:

~~~dart
final requestJson = await licenseManager.createActivationRequestFile(
  deviceLabel: 'Equipo de trabajo',
);
// Guarda requestJson como archivo UTF-8 con extensión .req.
// El usuario entrega ese archivo al administrador del LicenceManager.
~~~

2. El administrador importa .req en el panel privado y emite el archivo .lic.
3. La aplicación permite al usuario seleccionar el .lic y leer su contenido UTF-8.
4. Importa el contenido:

~~~dart
final license = await licenseManager.importLicense(licenseFileContents);
print(license.plan);
~~~

5. Comprueba el estado en cada arranque o antes de habilitar funciones:

~~~dart
final status = await licenseManager.checkLicense();

if (status.isValid) {
  // Habilitar la aplicación según status.license!.features.
} else if (status.isMissing) {
  // Mostrar el flujo de solicitud de activación.
} else {
  // Mostrar status.message y solicitar intervención del usuario.
}
~~~

La selección/lectura de archivos y la escritura en Descargas son responsabilidad de la aplicación anfitriona. El SDK devuelve y acepta contenido, no abre diálogos ni depende de un plugin de selección de archivos concreto.

## Contrato criptográfico

- Solicitud: JSON LM-REQUEST, versión 1.
- device_key_thumbprint: SHA-256 hexadecimal minúsculo del DER SubjectPublicKeyInfo de la clave pública Ed25519 de instalación. Se usa el prefijo ASN.1 DER estándar para Ed25519, seguido de los 32 bytes raw de clave pública.
- Licencia: JWS Compact UTF-8 con alg=EdDSA, typ=LM-LICENSE y kid.
- kid: primeros 8 bytes (16 caracteres hex) de SHA-256 sobre los 32 bytes raw de la clave pública del emisor.
- Claims: iss, aud, sub, jti, ver, customer_ref, device_key_thumbprint, platform, plan, iat, nbf, features y exp para planes no perpetuos.
- Planes: 60d, 120d, 6m, 1y, lifetime. lifetime no debe contener exp.

El SDK fija Ed25519 y no negocia alg desde el archivo. No acepta una firma inválida, una clave kid desconocida, un producto, plataforma o instalación distintos, claims incompletos, una fecha futura no vigente ni una licencia vencida.

## Almacén de datos por plataforma

Por defecto, la semilla privada Ed25519 de la instalación y el JWS importado se guardan mediante flutter_secure_storage. La app puede inyectar otro LicenseKeyValueStorage, pero en producción debe usar una implementación respaldada por almacenamiento cifrado del sistema operativo. No sustituyas este adaptador por SharedPreferences, archivos JSON ni almacenamiento en texto plano.

**Android:** flutter_secure_storage 10.x utiliza cifrado con claves gestionadas por Android Keystore y requiere Android API 23 o posterior. Configura la aplicación para evitar que Android restaure datos cifrados sin las claves del Keystore. Revisa la guía oficial del plugin y configura android:allowBackup="false"/las reglas de exclusión de backup según la política de la aplicación.

**Windows:** en la versión 10.3.4, el plugin almacena datos cifrados en archivos en lugar de usar Windows Credential Manager. Por tanto, protege el perfil de usuario y las copias de seguridad del equipo, y verifica el comportamiento real en la versión de Windows que utilizarán las aplicaciones.

La semilla se almacena como secreto protegido y se reconstruye en memoria para derivar la clave pública. Es una solución portable, pero no equivale a una clave Ed25519 no exportable dentro del hardware seguro. Un dispositivo comprometido, una aplicación modificada o la copia completa de datos del usuario pueden reducir la protección. No se afirma resistencia absoluta contra ingeniería inversa.

No implementes sincronización online, verificación remota ni revocación inmediata en el cliente. El contrato de esta fase es validación offline.

## Pruebas

~~~bash
cd packages/license_sdk
flutter pub get
flutter analyze
flutter test
~~~

Las pruebas cubren creación de solicitudes, persistencia de identidad, vector DER, verificación de firma, claims básicos, expiración, licencia perpetua, vinculación a producto/instalación, rotación de claves e importación. Se deben completar pruebas de integración en dispositivos físicos/emuladores Android y Windows antes de liberar.

## API pública

- LicenseManager.createActivationRequest()
- LicenseManager.createActivationRequestFile()
- LicenseManager.importLicense()
- LicenseManager.checkLicense()
- LicenseManager.removeLicense()
- LicenseManager.resetInstallation()

resetInstallation() genera una identidad nueva en la siguiente solicitud. La licencia anterior deja de pertenecer a esa instalación.
