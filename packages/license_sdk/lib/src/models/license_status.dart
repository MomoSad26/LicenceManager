import 'license.dart';

enum LicenseStatusKind {
  missing,
  valid,
  invalid,
}

class LicenseStatus {
  const LicenseStatus._({
    required this.kind,
    this.license,
    this.errorCode,
    this.message,
  });

  const LicenseStatus.missing()
      : this._(kind: LicenseStatusKind.missing);

  LicenseStatus.valid(License license)
      : this._(kind: LicenseStatusKind.valid, license: license);

  LicenseStatus.invalid({
    required String errorCode,
    required String message,
  }) : this._(
          kind: LicenseStatusKind.invalid,
          errorCode: errorCode,
          message: message,
        );

  final LicenseStatusKind kind;
  final License? license;
  final String? errorCode;
  final String? message;

  bool get isValid => kind == LicenseStatusKind.valid;
  bool get isMissing => kind == LicenseStatusKind.missing;
}
