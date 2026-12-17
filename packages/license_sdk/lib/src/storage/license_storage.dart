import 'dart:convert';

import 'license_key_value_storage.dart';

/// Almacenamiento aislado por producto. Nunca escribe la semilla en texto plano.
class LicenseStorage {
  LicenseStorage(
    this._storage, {
    required String productId,
  }) : _prefix = 'lm.v1.' +
            base64Url.encode(utf8.encode(productId)).replaceAll('=', '');

  final LicenseKeyValueStorage _storage;
  final String _prefix;

  String get _seedKey => '$_prefix.device_seed';
  String get _licenseKey => '$_prefix.license_jws';

  Future<String?> readInstallationSeed() => _storage.read(_seedKey);

  Future<void> writeInstallationSeed(String value) =>
      _storage.write(_seedKey, value);

  Future<String?> readLicense() => _storage.read(_licenseKey);

  Future<void> writeLicense(String token) =>
      _storage.write(_licenseKey, token);

  Future<void> deleteLicense() => _storage.delete(_licenseKey);

  /// Borra identidad y licencia. La licencia anterior dejará de validar.
  Future<void> resetInstallation() async {
    await _storage.delete(_licenseKey);
    await _storage.delete(_seedKey);
  }
}
