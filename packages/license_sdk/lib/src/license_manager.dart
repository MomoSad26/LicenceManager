import 'activation/activation_service.dart';
import 'device_identity/device_identity.dart';
import 'license_import/license_importer.dart';
import 'license_verifier/license_verifier.dart';
import 'models/activation_request.dart';
import 'models/license.dart';
import 'models/license_status.dart';
import 'storage/license_key_value_storage.dart';
import 'storage/license_storage.dart';

/// Punto de entrada del SDK para una aplicación Flutter.
/// Configura un LicenseManager por producto y plataforma.
class LicenseManager {
  LicenseManager({
    required this.productId,
    required this.issuerId,
    required this.platform,
    required Map<String, String> trustedPublicKeys,
    LicenseKeyValueStorage? secureStorage,
    DateTime Function()? clock,
    this.defaultDeviceLabel = 'Instalación local',
  }) : _clock = clock ?? DateTime.now {
    if (productId.trim().isEmpty || productId.length > 200) {
      throw ArgumentError.value(productId, 'productId', 'Identificador no válido.');
    }

    final storage = secureStorage ?? FlutterSecureLicenseStorage();
    _licenseStorage = LicenseStorage(storage, productId: productId);
    _identityService = DeviceIdentityService(_licenseStorage);
    _activationService = ActivationService(
      identityService: _identityService,
      productId: productId,
      platform: platform,
      clock: _clock,
      defaultDeviceLabel: defaultDeviceLabel,
    );
    _verifier = LicenseVerifier(
      issuerId: issuerId,
      productId: productId,
      platform: platform,
      trustedPublicKeysBase64Url: trustedPublicKeys,
      clock: _clock,
    );
    _importer = LicenseImporter(
      storage: _licenseStorage,
      identityService: _identityService,
      verifier: _verifier,
    );
  }

  final String productId;
  final String issuerId;
  final String platform;
  final String defaultDeviceLabel;
  final DateTime Function() _clock;

  late final LicenseStorage _licenseStorage;
  late final DeviceIdentityService _identityService;
  late final ActivationService _activationService;
  late final LicenseVerifier _verifier;
  late final LicenseImporter _importer;

  /// Crea la solicitud LM-REQUEST v1. No necesita conexión a Internet.
  Future<ActivationRequest> createActivationRequest({
    String? deviceLabel,
  }) {
    return _activationService.createRequest(deviceLabel: deviceLabel);
  }

  /// Contenido JSON UTF-8 para guardar como archivo .req.
  Future<String> createActivationRequestFile({
    String? deviceLabel,
    bool pretty = true,
  }) async {
    final request = await createActivationRequest(deviceLabel: deviceLabel);
    return request.toJson(pretty: pretty);
  }

  /// Verifica y almacena la licencia .lic para esta instalación.
  Future<License> importLicense(String licenseFileContent) {
    return _importer.importLicense(licenseFileContent);
  }

  /// Comprueba la licencia almacenada sin realizar llamadas de red.
  Future<LicenseStatus> checkLicense() async {
    final token = await _licenseStorage.readLicense();
    if (token == null || token.trim().isEmpty) {
      return const LicenseStatus.missing();
    }

    final identity = await _identityService.loadOrCreate();
    try {
      final license = await _verifier.verify(
        token,
        localDeviceThumbprint: identity.thumbprint,
      );
      return LicenseStatus.valid(license);
    } on LicenseVerificationException catch (error) {
      return LicenseStatus.invalid(
        errorCode: error.code.name,
        message: error.message,
      );
    }
  }

  /// Elimina la licencia importada, pero conserva la identidad de instalación.
  Future<void> removeLicense() => _licenseStorage.deleteLicense();

  /// Restablece identidad y licencia. Una solicitud nueva será de otra instalación.
  Future<void> resetInstallation() async {
    await _licenseStorage.resetInstallation();
    _identityService.invalidateCache();
  }
}
