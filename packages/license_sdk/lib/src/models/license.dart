/// Claims de una licencia cuya firma ya fue verificada.
class License {
  License._(Map<String, dynamic> source)
      : claims = _freezeClaims(source);

  factory License.fromVerifiedClaims(Map<String, dynamic> claims) {
    return License._(claims);
  }

  final Map<String, dynamic> claims;

  static Map<String, dynamic> _freezeClaims(Map<String, dynamic> source) {
    final copy = Map<String, dynamic>.from(source);
    final features = copy['features'];
    if (features is List) {
      copy['features'] = List<Object?>.unmodifiable(features);
    }
    return Map<String, dynamic>.unmodifiable(copy);
  }

  String get licenseId => claims['sub'] as String;
  String get productId => claims['aud'] as String;
  String get issuerId => claims['iss'] as String;
  String get platform => claims['platform'] as String;
  String get customerRef => claims['customer_ref'] as String;
  String get plan => claims['plan'] as String;
  String get deviceKeyThumbprint =>
      claims['device_key_thumbprint'] as String;
  List<String> get features =>
      List<String>.unmodifiable((claims['features'] as List).cast<String>());
  DateTime get issuedAt => DateTime.fromMillisecondsSinceEpoch(
        (claims['iat'] as int) * 1000,
        isUtc: true,
      );
  DateTime get notBefore => DateTime.fromMillisecondsSinceEpoch(
        (claims['nbf'] as int) * 1000,
        isUtc: true,
      );
  bool get isLifetime => plan == 'lifetime';

  DateTime? get expiresAt {
    final value = claims['exp'];
    if (value == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(
      (value as int) * 1000,
      isUtc: true,
    );
  }
}
