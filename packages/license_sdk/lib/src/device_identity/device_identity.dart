import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import '../storage/license_storage.dart';

/// Identidad Ed25519 persistente de una instalación de la aplicación.
class DeviceIdentity {
  const DeviceIdentity({
    required this.keyPair,
    required this.publicKeyBytes,
    required this.thumbprint,
  });

  final SimpleKeyPair keyPair;
  final List<int> publicKeyBytes;

  /// SHA-256(DER SubjectPublicKeyInfo), hexadecimal en minúsculas.
  final String thumbprint;
}

class DeviceIdentityService {
  DeviceIdentityService(this._storage);

  static const List<int> _ed25519SpkiPrefix = <int>[
    0x30, 0x2a, 0x30, 0x05, 0x06, 0x03,
    0x2b, 0x65, 0x70, 0x03, 0x21, 0x00,
  ];

  final LicenseStorage _storage;
  Future<DeviceIdentity>? _pending;

  /// Crea la identidad una sola vez y la recupera en ejecuciones posteriores.
  /// La semilla se conserva en el almacenamiento seguro proporcionado.
  Future<DeviceIdentity> loadOrCreate() {
    return _pending ??= _loadOrCreate();
  }

  /// Invalida la caché después de un restablecimiento de identidad.
  void invalidateCache() {
    _pending = null;
  }

  Future<DeviceIdentity> _loadOrCreate() async {
    final algorithm = Ed25519();
    final storedSeed = await _storage.readInstallationSeed();
    final List<int> seed;

    if (storedSeed == null) {
      seed = List<int>.generate(
        32,
        (_) => Random.secure().nextInt(256),
        growable: false,
      );
      await _storage.writeInstallationSeed(_encodeBase64Url(seed));
    } else {
      seed = _decodeBase64Url(storedSeed);
      if (seed.length != 32) {
        throw StateError('La semilla de identidad almacenada no es válida.');
      }
    }

    final keyPair = await algorithm.newKeyPairFromSeed(seed);
    final publicKey = await keyPair.extractPublicKey();
    if (publicKey is! SimplePublicKey || publicKey.bytes.length != 32) {
      throw StateError('No se pudo obtener una clave pública Ed25519 válida.');
    }

    final der = <int>[..._ed25519SpkiPrefix, ...publicKey.bytes];
    final digest = await Sha256().hash(der);
    final thumbprint = digest.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();

    return DeviceIdentity(
      keyPair: keyPair,
      publicKeyBytes: List<int>.unmodifiable(publicKey.bytes),
      thumbprint: thumbprint,
    );
  }

  static String _encodeBase64Url(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  static List<int> _decodeBase64Url(String value) {
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(value)) {
      throw StateError('La semilla almacenada no tiene Base64URL válido.');
    }
    final decoded = base64Url.decode(
      value + ('=' * ((4 - value.length % 4) % 4)),
    );
    if (_encodeBase64Url(decoded) != value) {
      throw StateError('La semilla almacenada no tiene codificación canónica.');
    }
    return decoded;
  }
}
