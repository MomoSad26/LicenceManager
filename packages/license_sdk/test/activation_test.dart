import 'package:flutter_test/flutter_test.dart';
import 'package:license_sdk/license_sdk.dart';

import 'support/memory_storage.dart';

void main() {
  test('crea LM-REQUEST v1 con el contrato del backend', () async {
    final storage = MemoryStorage();
    final manager = LicenseManager(
      productId: 'com.example.inventory',
      issuerId: 'https://licenses.example.test',
      platform: 'android',
      trustedPublicKeys: <String, String>{
        '0000000000000000': 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
      },
      secureStorage: storage,
      clock: () => DateTime.utc(2026, 12, 17, 12),
    );

    final request = await manager.createActivationRequest(
      deviceLabel: 'Teléfono de prueba',
    );
    final json = request.toJsonMap();

    expect(json['format'], 'LM-REQUEST');
    expect(json['version'], 1);
    expect(json['product_id'], 'com.example.inventory');
    expect(json['platform'], 'android');
    expect(
      json['request_id'],
      matches(RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      )),
    );
    expect(json['device_key_thumbprint'], matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(json['device_label'], 'Teléfono de prueba');
    expect(json['created_at'], '2026-12-17T12:00:00.000Z');
  });

  test('la identidad se conserva entre instancias del SDK', () async {
    final storage = MemoryStorage();
    LicenseManager buildManager() => LicenseManager(
          productId: 'com.example.inventory',
          issuerId: 'https://licenses.example.test',
          platform: 'windows',
          trustedPublicKeys: <String, String>{
            '0000000000000000': 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
          },
          secureStorage: storage,
        );

    final first = buildManager();
    final second = buildManager();
    final one = await first.createActivationRequest();
    final two = await second.createActivationRequest();
    expect(two.deviceKeyThumbprint, one.deviceKeyThumbprint);

    await first.resetInstallation();
    final three = await first.createActivationRequest();
    expect(three.deviceKeyThumbprint, isNot(one.deviceKeyThumbprint));
  });
}
