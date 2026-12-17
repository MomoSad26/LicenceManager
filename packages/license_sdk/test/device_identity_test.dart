import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:license_sdk/src/device_identity/device_identity.dart';
import 'package:license_sdk/src/storage/license_storage.dart';

import 'support/memory_storage.dart';

void main() {
  test('usa SHA-256 de SubjectPublicKeyInfo DER como espera el backend', () async {
    const productId = 'com.example.der-test';
    const seedBase64Url = 'nWGxne_9WmC6hEr0kuwsxERJxWl7MmkZcDusAxyuf2A';
    final productNamespace =
        base64Url.encode(utf8.encode(productId)).replaceAll('=', '');
    final storage = MemoryStorage()
      ..values['lm.v1.' + productNamespace + '.device_seed'] =
          seedBase64Url;

    final identity = await DeviceIdentityService(
      LicenseStorage(storage, productId: productId),
    ).loadOrCreate();

    // Vector RFC 8032: semilla 9d61...7f60 y clave pública d75a...511a.
    expect(
      identity.thumbprint,
      '06e3fd8fda29bb60ab59557de61edb0aecdb231134be30e75b455f8e1b792fa9',
    );
  });
}
