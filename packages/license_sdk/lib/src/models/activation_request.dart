import 'dart:convert';

/// Solicitud JSON que el administrador importa en el panel emisor.
class ActivationRequest {
  const ActivationRequest({
    required this.requestId,
    required this.productId,
    required this.platform,
    required this.deviceKeyThumbprint,
    required this.deviceLabel,
    required this.createdAt,
  });

  final String requestId;
  final String productId;
  final String platform;
  final String deviceKeyThumbprint;
  final String deviceLabel;
  final DateTime createdAt;

  Map<String, Object?> toJsonMap() => <String, Object?>{
        'format': 'LM-REQUEST',
        'version': 1,
        'request_id': requestId,
        'product_id': productId,
        'platform': platform,
        'device_key_thumbprint': deviceKeyThumbprint,
        'device_label': deviceLabel,
        'created_at': createdAt.toUtc().toIso8601String(),
      };

  /// Devuelve el contenido UTF-8 que debe guardarse con extensión .req.
  String toJson({bool pretty = true}) {
    if (pretty) {
      return const JsonEncoder.withIndent('  ').convert(toJsonMap());
    }
    return jsonEncode(toJsonMap());
  }
}
