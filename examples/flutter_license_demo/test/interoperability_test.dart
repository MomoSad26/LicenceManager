import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:license_sdk/license_sdk.dart';

class TestStorage implements LicenseKeyValueStorage {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

void main() {
  test('importa una licencia emitida por el backend Python', () async {
    final fixture = jsonDecode(
      File('test/fixtures/backend_license.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final request = fixture['request'] as Map<String, dynamic>;
    final product = request['product_id'] as String;
    final namespace = base64Url.encode(utf8.encode(product)).replaceAll('=', '');
    final storage = TestStorage()
      ..values['lm.v1.$namespace.device_seed'] =
          fixture['test_device_seed'] as String;
    final manager = LicenseManager(
      productId: product,
      issuerId: 'https://licenses.example.test',
      platform: request['platform'] as String,
      trustedPublicKeys: {
        fixture['kid'] as String: fixture['public_key'] as String,
      },
      secureStorage: storage,
      clock: () => DateTime.utc(2026, 12, 17, 12),
    );
    final generated = await manager.createActivationRequest();
    expect(generated.deviceKeyThumbprint, request['device_key_thumbprint']);
    final license = await manager.importLicense(fixture['license'] as String);
    expect(license.customerRef, 'PILOT');
    expect((await manager.checkLicense()).isValid, isTrue);
  });
}
