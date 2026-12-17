import 'dart:math';

import '../device_identity/device_identity.dart';
import '../models/activation_request.dart';

class ActivationService {
  ActivationService({
    required DeviceIdentityService identityService,
    required this.productId,
    required this.platform,
    required DateTime Function() clock,
    this.defaultDeviceLabel = 'Instalación local',
  })  : _identityService = identityService,
        _clock = clock;

  final DeviceIdentityService _identityService;
  final String productId;
  final String platform;
  final DateTime Function() _clock;
  final String defaultDeviceLabel;

  Future<ActivationRequest> createRequest({String? deviceLabel}) async {
    final identity = await _identityService.loadOrCreate();
    final label = deviceLabel?.trim();
    return ActivationRequest(
      requestId: _newUuidV4(),
      productId: productId,
      platform: platform,
      deviceKeyThumbprint: identity.thumbprint,
      deviceLabel:
          (label == null || label.isEmpty) ? defaultDeviceLabel : label,
      createdAt: _clock().toUtc(),
    );
  }

  String _newUuidV4() {
    final bytes = List<int>.generate(
      16,
      (_) => Random.secure().nextInt(256),
      growable: false,
    );
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return hex.substring(0, 8) + '-' +
        hex.substring(8, 12) + '-' +
        hex.substring(12, 16) + '-' +
        hex.substring(16, 20) + '-' +
        hex.substring(20, 32);
  }
}
