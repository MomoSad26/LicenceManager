import 'package:flutter_test/flutter_test.dart';
import 'package:license_sdk/license_sdk.dart';

import 'support/license_fixture.dart';

void main() {
  final now = DateTime.utc(2026, 12, 17, 12);
  final thumbprint = List<String>.filled(64, 'a').join();
  late LicenseFixture issuer;

  setUp(() async {
    issuer = await LicenseFixture.create();
  });

  LicenseVerifier verifier({
    String productId = 'com.example.inventory',
    String platform = 'android',
    DateTime Function()? clock,
  }) {
    return LicenseVerifier(
      issuerId: 'https://licenses.example.test',
      productId: productId,
      platform: platform,
      trustedPublicKeysBase64Url: issuer.trustedKeys,
      clock: clock ?? (() => now),
    );
  }

  test('acepta licencia JWS Ed25519 válida', () async {
    final token = await issuer.sign(validClaims(
      deviceThumbprint: thumbprint,
      now: now,
    ));
    final result = await verifier().verify(
      token,
      localDeviceThumbprint: thumbprint,
    );

    expect(result.licenseId, 'lic_test_001');
    expect(result.productId, 'com.example.inventory');
    expect(result.plan, '60d');
    expect(result.features, contains('core'));
  });

  test('rechaza una licencia cuyo payload fue alterado', () async {
    final token = await issuer.sign(validClaims(
      deviceThumbprint: thumbprint,
      now: now,
    ));
    final parts = token.split('.');
    final changedPayload = parts[1].substring(0, parts[1].length - 1) +
        (parts[1].endsWith('A') ? 'B' : 'A');

    await expectLater(
      verifier().verify(
        parts[0] + '.' + changedPayload + '.' + parts[2],
        localDeviceThumbprint: thumbprint,
      ),
      throwsA(isA<LicenseVerificationException>()),
    );
  });

  test('rechaza una licencia emitida para otro producto', () async {
    final token = await issuer.sign(validClaims(
      deviceThumbprint: thumbprint,
      now: now,
      productId: 'com.example.other',
    ));

    await expectLater(
      verifier().verify(token, localDeviceThumbprint: thumbprint),
      throwsA(
        isA<LicenseVerificationException>().having(
          (error) => error.code,
          'code',
          LicenseErrorCode.wrongProduct,
        ),
      ),
    );
  });

  test('rechaza una licencia ligada a otra instalación', () async {
    final token = await issuer.sign(validClaims(
      deviceThumbprint: thumbprint,
      now: now,
    ));
    final otherThumbprint = List<String>.filled(64, 'b').join();

    await expectLater(
      verifier().verify(token, localDeviceThumbprint: otherThumbprint),
      throwsA(
        isA<LicenseVerificationException>().having(
          (error) => error.code,
          'code',
          LicenseErrorCode.wrongInstallation,
        ),
      ),
    );
  });

  test('rechaza licencia expirada', () async {
    final issuedAt = now.subtract(const Duration(days: 2));
    final claims = validClaims(
      deviceThumbprint: thumbprint,
      now: issuedAt,
    );
    claims['exp'] = issuedAt.millisecondsSinceEpoch ~/ 1000 + 24 * 60 * 60;
    final token = await issuer.sign(claims);

    await expectLater(
      verifier().verify(token, localDeviceThumbprint: thumbprint),
      throwsA(
        isA<LicenseVerificationException>().having(
          (error) => error.code,
          'code',
          LicenseErrorCode.expired,
        ),
      ),
    );
  });

  test('acepta licencia lifetime solamente sin exp', () async {
    final claims = validClaims(
      deviceThumbprint: thumbprint,
      now: now,
      plan: 'lifetime',
    );
    final token = await issuer.sign(claims);
    final license = await verifier().verify(
      token,
      localDeviceThumbprint: thumbprint,
    );

    expect(license.isLifetime, isTrue);
    expect(license.expiresAt, isNull);
  });

  test('acepta claves antiguas y nuevas durante una rotación', () async {
    final newIssuer = await LicenseFixture.create();
    final keys = <String, String>{
      ...issuer.trustedKeys,
      ...newIssuer.trustedKeys,
    };
    final token = await newIssuer.sign(validClaims(
      deviceThumbprint: thumbprint,
      now: now,
    ));
    final rotationVerifier = LicenseVerifier(
      issuerId: 'https://licenses.example.test',
      productId: 'com.example.inventory',
      platform: 'android',
      trustedPublicKeysBase64Url: keys,
      clock: () => now,
    );

    final license = await rotationVerifier.verify(
      token,
      localDeviceThumbprint: thumbprint,
    );
    expect(license.licenseId, 'lic_test_001');
  });
}
