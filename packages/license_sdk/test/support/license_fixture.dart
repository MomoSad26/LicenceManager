import 'dart:convert';

import 'package:cryptography/cryptography.dart';

class LicenseFixture {
  LicenseFixture({
    required this.keyPair,
    required this.kid,
    required this.publicKeyBase64Url,
  });

  final SimpleKeyPair keyPair;
  final String kid;
  final String publicKeyBase64Url;

  Map<String, String> get trustedKeys => <String, String>{
        kid: publicKeyBase64Url,
      };

  static Future<LicenseFixture> create() async {
    final algorithm = Ed25519();
    final keyPair = await algorithm.newKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    if (publicKey is! SimplePublicKey) {
      throw StateError('La clave pública de la prueba no es Ed25519 raw.');
    }
    final digest = await Sha256().hash(publicKey.bytes);
    final kid = digest.bytes
        .take(8)
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return LicenseFixture(
      keyPair: keyPair,
      kid: kid,
      publicKeyBase64Url:
          base64Url.encode(publicKey.bytes).replaceAll('=', ''),
    );
  }

  Future<String> sign(Map<String, Object?> claims) async {
    final header = <String, Object?>{
      'alg': 'EdDSA',
      'kid': kid,
      'typ': 'LM-LICENSE',
    };
    final first = _base64Url(utf8.encode(jsonEncode(header)));
    final second = _base64Url(utf8.encode(jsonEncode(claims)));
    final input = utf8.encode(first + '.' + second);
    final signature = await Ed25519().sign(input, keyPair: keyPair);
    return first + '.' + second + '.' + _base64Url(signature.bytes);
  }

  static String _base64Url(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');
}

Map<String, Object?> validClaims({
  required String deviceThumbprint,
  required DateTime now,
  String productId = 'com.example.inventory',
  String platform = 'android',
  String plan = '60d',
}) {
  final issuedAt = now.toUtc().millisecondsSinceEpoch ~/ 1000;
  final claims = <String, Object?>{
    'iss': 'https://licenses.example.test',
    'aud': productId,
    'sub': 'lic_test_001',
    'jti': 'lic_test_001',
    'ver': 1,
    'customer_ref': 'CUSTOMER-01',
    'device_key_thumbprint': deviceThumbprint,
    'platform': platform,
    'plan': plan,
    'iat': issuedAt,
    'nbf': issuedAt,
    'features': <String>['core'],
  };
  if (plan != 'lifetime') {
    claims['exp'] = issuedAt + 60 * 24 * 60 * 60;
  }
  return claims;
}
