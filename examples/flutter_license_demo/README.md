# Piloto Flutter de licencias

Aplicación de prueba para exportar una solicitud, emitir una licencia en el panel e importarla y verificarla sin conexión. Requiere Flutter y las herramientas de compilación de Android o Windows.

## Preparación

Desde esta carpeta ejecuta `bash prepare_platforms.sh` y `flutter pub get`. El script genera los proyectos nativos con tu versión instalada de Flutter. En Windows puedes ejecutarlo desde Git Bash. Los proyectos generados se mantienen localmente. El script desactiva las copias de seguridad en el manifiesto Android generado para evitar restauraciones incompatibles con el almacén seguro. Comprueba que minSdk sea al menos 23.

## Configuración

Configura el backend siguiendo el README raíz. Incluye `com.example.inventory` en ALLOWED_PRODUCT_IDS. Desde backend ejecuta `python scripts/export_public_key_for_sdk.py` y toma el kid y public_key_base64url. El emisor debe coincidir exactamente con ISSUER_ID del backend.

Con un dispositivo conectado, ejecuta desde esta carpeta sustituyendo los valores públicos

```bash
flutter run -d DEVICE_ID --dart-define=LM_ISSUER=https://licenses.example.com --dart-define=LM_KID=KID --dart-define=LM_PUBLIC_KEY=PUBLIC_KEY
```

Puedes cambiar el producto con `--dart-define=LM_PRODUCT=...`. Nunca pases la clave privada del emisor a Flutter.

## Prueba manual

1. Exporta la solicitud .req desde el piloto y guárdala.
2. Abre el panel privado del backend e importa la solicitud en /issue. Selecciona cliente y plan y descarga el .lic.
3. Importa el .lic en el mismo dispositivo. Confirma que aparece una licencia válida.
4. Desconecta la red, verifica de nuevo y reinicia la aplicación. Comprueba que la licencia sigue válida.
5. Repite en Android y Windows. Una licencia de una instalación distinta debe rechazarse. Conserva la misma identidad durante la prueba.

El análisis y las pruebas automatizadas del SDK complementan esta prueba nativa. La validación offline no propaga revocaciones inmediatas y depende del reloj y del almacenamiento local.

## Prueba cruzada automatizada

Ejecuta `flutter test` para importar un JWS producido por el backend Python y comprobar la huella de instalación. Para regenerar el vector, instala las dependencias del backend y ejecuta `python tool/generate_fixture.py`. El vector contiene semillas públicas de prueba y jamás debe utilizarse para emitir licencias reales. El workflow License demo analiza, prueba y compila los runners en CI. La prueba nativa completa requiere dispositivos o equipos de prueba.
