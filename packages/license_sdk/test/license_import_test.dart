import 'package:flutter_test/flutter_test.dart';
import 'package:license_sdk/license_sdk.dart';

import 'support/license_fixture.dart';
import 'support/memory_storage.dart';

void main() {
  test('solo guarda una licencia después de verificarla', () async {
    final storage = MemoryStorage();
    final issuer = await LicenseFixture.create();
    final now = DateTime.utc(2026, 12, 17, 12);
    final manager = LicenseManager(
      productId: 'com.example.inventory',
      issuerId: 'https://licenses.example.test',
      platform: 'android',
      trustedPublicKeys: issuer.trustedKeys,
      secureStorage: storage,
      clock: () => now,
    );

    final request = await manager.createActivationRequest();
    final token = await issuer.sign(validClaims(
      deviceThumbprint: request.deviceKeyThumbprint,
      now: now,
    ));
    final imported = await manager.importLicense(token);

    expect(imported.licenseId, 'lic_test_001');
    final status = await manager.checkLicense();
    expect(status.isValid, isTrue);
    expect(status.license?.licenseId, 'lic_test_001');
  });

  test('no almacena una licencia inválida', () async {
    final storage = MemoryStorage();
    final issuer = await LicenseFixture.create();
    final manager = LicenseManager(
      productId: 'com.example.inventory',
      issuerId: 'https://licenses.example.test',
      platform: 'android',
      trustedPublicKeys: issuer.trustedKeys,
      secureStorage: storage,
    );

    await expectLater(
      manager.importLicense('esto-no-es-un-jws'),
      throwsA(isA<LicenseVerificationException>()),
    );
    expect((await manager.checkLicense()).isMissing, isTrue);
  });
}
