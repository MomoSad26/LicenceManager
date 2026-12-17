import '../device_identity/device_identity.dart';
import '../license_verifier/license_verifier.dart';
import '../models/license.dart';
import '../storage/license_storage.dart';

class LicenseImporter {
  LicenseImporter({
    required LicenseStorage storage,
    required DeviceIdentityService identityService,
    required LicenseVerifier verifier,
  })  : _storage = storage,
        _identityService = identityService,
        _verifier = verifier;

  final LicenseStorage _storage;
  final DeviceIdentityService _identityService;
  final LicenseVerifier _verifier;

  /// Verifica primero el archivo. Solo guarda el JWS si todas las reglas pasan.
  Future<License> importLicense(String content) async {
    final identity = await _identityService.loadOrCreate();
    final normalized = content.trim();
    final license = await _verifier.verify(
      normalized,
      localDeviceThumbprint: identity.thumbprint,
    );
    await _storage.writeLicense(normalized);
    return license;
  }
}
