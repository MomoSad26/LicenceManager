import 'dart:convert';

import 'package:cryptography/cryptography.dart';

import '../models/license.dart';

enum LicenseErrorCode {
  malformedToken,
  unsupportedAlgorithm,
  unknownSigningKey,
  invalidSignature,
  malformedPayload,
  wrongIssuer,
  wrongProduct,
  wrongPlatform,
  wrongInstallation,
  invalidClaims,
  notYetValid,
  expired,
}

class LicenseVerificationException implements Exception {
  const LicenseVerificationException(this.code, this.message);

  final LicenseErrorCode code;
  final String message;

  @override
  String toString() => 'LicenseVerificationException($code): $message';
}

/// Verifica JWS Compact con Ed25519 y el contrato LM-LICENSE v1.
class LicenseVerifier {
  LicenseVerifier({
    required this.issuerId,
    required this.productId,
    required this.platform,
    required Map<String, String> trustedPublicKeysBase64Url,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    if (issuerId.trim().isEmpty) {
      throw ArgumentError.value(issuerId, 'issuerId', 'No puede estar vacío.');
    }
    if (productId.trim().isEmpty) {
      throw ArgumentError.value(productId, 'productId', 'No puede estar vacío.');
    }
    if (!const <String>{
      'android',
      'windows',
      'ios',
      'macos',
      'linux',
    }.contains(platform)) {
      throw ArgumentError.value(platform, 'platform', 'Plataforma no admitida.');
    }

    final parsed = <String, List<int>>{};
    for (final entry in trustedPublicKeysBase64Url.entries) {
      if (!RegExp(r'^[0-9a-f]{16}$').hasMatch(entry.key)) {
        throw ArgumentError('kid no válido en el conjunto de claves confiables.');
      }
      final bytes = _decodeBase64Url(entry.value);
      if (bytes.length != 32) {
        throw ArgumentError('Cada clave pública Ed25519 debe tener 32 bytes.');
      }
      parsed[entry.key] = List<int>.unmodifiable(bytes);
    }
    if (parsed.isEmpty) {
      throw ArgumentError('Debe configurarse al menos una clave pública confiable.');
    }
    _publicKeys = Map<String, List<int>>.unmodifiable(parsed);
  }

  final String issuerId;
  final String productId;
  final String platform;
  final DateTime Function() _clock;
  late final Map<String, List<int>> _publicKeys;

  static const int _maxTokenLength = 32000;
  static const Set<String> _allowedPlans = <String>{
    '60d',
    '120d',
    '6m',
    '1y',
    'lifetime',
  };

  Future<License> verify(
    String token, {
    required String localDeviceThumbprint,
  }) async {
    final normalized = token.trim();
    if (normalized.isEmpty || normalized.length > _maxTokenLength) {
      _fail(
        LicenseErrorCode.malformedToken,
        'La licencia está vacía o supera el tamaño máximo permitido.',
      );
    }

    final parts = normalized.split('.');
    if (parts.length != 3) {
      _fail(
        LicenseErrorCode.malformedToken,
        'El archivo no contiene un JWS Compact válido.',
      );
    }

    final List<int> headerBytes;
    final List<int> payloadBytes;
    final List<int> signatureBytes;
    try {
      headerBytes = _decodeBase64Url(parts[0]);
      payloadBytes = _decodeBase64Url(parts[1]);
      signatureBytes = _decodeBase64Url(parts[2]);
    } on FormatException {
      _fail(
        LicenseErrorCode.malformedToken,
        'Uno de los segmentos JWS no tiene Base64URL válido.',
      );
    }

    final Map<String, dynamic> header;
    try {
      final decoded = jsonDecode(utf8.decode(headerBytes));
      if (decoded is! Map) throw const FormatException();
      header = Map<String, dynamic>.from(decoded);
    } on Object {
      _fail(
        LicenseErrorCode.malformedToken,
        'La cabecera protegida del JWS no es JSON válido.',
      );
    }

    if (header.length != 3 ||
        header['alg'] != 'EdDSA' ||
        header['typ'] != 'LM-LICENSE' ||
        header['kid'] is! String) {
      _fail(
        LicenseErrorCode.unsupportedAlgorithm,
        'Solo se admite alg=EdDSA y typ=LM-LICENSE con kid.',
      );
    }

    final kid = header['kid'] as String;
    final publicKeyBytes = _publicKeys[kid];
    if (publicKeyBytes == null) {
      _fail(
        LicenseErrorCode.unknownSigningKey,
        'La licencia utiliza una clave de firma que esta app no reconoce.',
      );
    }

    final expectedKid = await _keyId(publicKeyBytes);
    if (expectedKid != kid) {
      _fail(
        LicenseErrorCode.unknownSigningKey,
        'El identificador kid no corresponde a la clave pública configurada.',
      );
    }

    if (signatureBytes.length != 64) {
      _fail(
        LicenseErrorCode.invalidSignature,
        'La firma Ed25519 no tiene la longitud esperada.',
      );
    }

    final signature = Signature(
      bytes: signatureBytes,
      publicKey: SimplePublicKey(
        publicKeyBytes,
        type: KeyPairType.ed25519,
      ),
    );
    final signedBytes = utf8.encode(parts[0] + '.' + parts[1]);
    final bool validSignature;
    try {
      validSignature = await Ed25519().verify(
        signedBytes,
        signature: signature,
      );
    } on Object {
      _fail(
        LicenseErrorCode.invalidSignature,
        'No se pudo verificar la firma Ed25519.',
      );
    }
    if (!validSignature) {
      _fail(
        LicenseErrorCode.invalidSignature,
        'La firma digital no coincide. El archivo pudo ser alterado.',
      );
    }

    final Map<String, dynamic> claims;
    try {
      final decoded = jsonDecode(utf8.decode(payloadBytes));
      if (decoded is! Map) throw const FormatException();
      claims = Map<String, dynamic>.from(decoded);
    } on Object {
      _fail(
        LicenseErrorCode.malformedPayload,
        'El payload de la licencia no es un objeto JSON válido.',
      );
    }

    _validateClaims(claims, localDeviceThumbprint);
    return License.fromVerifiedClaims(claims);
  }

  void _validateClaims(
    Map<String, dynamic> claims,
    String localDeviceThumbprint,
  ) {
    if (claims['iss'] != issuerId) {
      _fail(LicenseErrorCode.wrongIssuer, 'El emisor de la licencia no coincide.');
    }
    if (claims['aud'] != productId) {
      _fail(
        LicenseErrorCode.wrongProduct,
        'La licencia pertenece a otro producto.',
      );
    }
    if (claims['platform'] != platform) {
      _fail(
        LicenseErrorCode.wrongPlatform,
        'La licencia pertenece a otra plataforma.',
      );
    }
    if (claims['device_key_thumbprint'] != localDeviceThumbprint) {
      _fail(
        LicenseErrorCode.wrongInstallation,
        'La licencia pertenece a otra instalación.',
      );
    }

    final licenseId = claims['sub'];
    final tokenId = claims['jti'];
    final customerRef = claims['customer_ref'];
    final version = claims['ver'];
    final plan = claims['plan'];
    final issuedAt = claims['iat'];
    final notBefore = claims['nbf'];
    final features = claims['features'];

    if (version != 1 ||
        licenseId is! String ||
        !licenseId.startsWith('lic_') ||
        tokenId != licenseId ||
        customerRef is! String ||
        customerRef.trim().isEmpty ||
        plan is! String ||
        !_allowedPlans.contains(plan) ||
        issuedAt is! int ||
        notBefore is! int ||
        features is! List ||
        features.isEmpty ||
        features.any((feature) => feature is! String || feature.isEmpty)) {
      _fail(
        LicenseErrorCode.invalidClaims,
        'Faltan claims obligatorios o alguno tiene un tipo o valor inválido.',
      );
    }

    final nowSeconds = _clock().toUtc().millisecondsSinceEpoch ~/ 1000;
    if (issuedAt > nowSeconds + 300 || notBefore < issuedAt) {
      _fail(
        LicenseErrorCode.invalidClaims,
        'Las fechas de emisión o inicio no son coherentes.',
      );
    }
    if (nowSeconds < notBefore) {
      _fail(
        LicenseErrorCode.notYetValid,
        'La licencia todavía no ha llegado a su fecha de vigencia.',
      );
    }

    final expiration = claims['exp'];
    if (plan == 'lifetime') {
      if (expiration != null) {
        _fail(
          LicenseErrorCode.invalidClaims,
          'Una licencia lifetime no debe incluir el claim exp.',
        );
      }
    } else {
      if (expiration is! int || expiration <= notBefore) {
        _fail(
          LicenseErrorCode.invalidClaims,
          'La fecha de expiración de la licencia no es válida.',
        );
      }
      if (nowSeconds >= expiration) {
        _fail(
          LicenseErrorCode.expired,
          'La licencia ha vencido.',
        );
      }
    }
  }

  Future<String> _keyId(List<int> publicKeyBytes) async {
    final digest = await Sha256().hash(publicKeyBytes);
    return digest.bytes
        .take(8)
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  static List<int> _decodeBase64Url(String value) {
    if (value.isEmpty || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(value)) {
      throw const FormatException('Base64URL no válido.');
    }
    final decoded = base64Url.decode(
      value + ('=' * ((4 - value.length % 4) % 4)),
    );
    if (base64Url.encode(decoded).replaceAll('=', '') != value) {
      throw const FormatException('Base64URL no canónico.');
    }
    return decoded;
  }

  Never _fail(LicenseErrorCode code, String message) {
    throw LicenseVerificationException(code, message);
  }
}
