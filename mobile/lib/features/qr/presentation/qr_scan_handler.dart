import 'package:blablax/core/qr/qr_payload.dart';
import 'package:blablax/features/contacts/data/models/public_profile.dart';
import 'package:blablax/features/contacts/data/repositories/contacts_repository.dart';

/// Outcome of resolving one scanned code. The scanner UI switches on
/// this — it never sees a raw string — so a non-BlablaX code and an
/// unknown user are both honest, non-crashing states.
sealed class QrScanResult {
  const QrScanResult();
}

/// The scanned code is not a BlablaX code at all (wrong scheme, wrong
/// version, random URL, garbage). Keep scanning; show the honest
/// "not a BlablaX code" message.
class QrScanNotBlablaX extends QrScanResult {
  const QrScanNotBlablaX();
}

/// A valid BlablaX code, but the server has no such user.
class QrScanUserNotFound extends QrScanResult {
  const QrScanUserNotFound();
}

/// A valid BlablaX code for a real user — show their profile sheet.
class QrScanFound extends QrScanResult {
  const QrScanFound(this.profile);

  final PublicProfile profile;
}

/// Pure scan-resolution logic, shared by the camera scanner screen and
/// the Contacts "enter an ID" flow (and unit-tested without a camera):
/// parse strictly, then fetch the public profile. Throws only
/// [AppException]s from the repository (network/server) — those are
/// rethrown for the caller to report; 404 is mapped to
/// [QrScanUserNotFound] here.
class QrScanHandler {
  QrScanHandler(this._repository);

  final ContactsRepository _repository;

  Future<QrScanResult> resolve(String? raw) async {
    final String? userId = QrPayload.tryParse(raw);
    if (userId == null) return const QrScanNotBlablaX();
    return resolveUserId(userId);
  }

  /// Resolves an already-validated user id (e.g. typed into the
  /// Contacts "enter an ID" flow) to the same outcome shape.
  Future<QrScanResult> resolveUserId(String userId) async {
    try {
      final PublicProfile profile =
          await _repository.getPublicProfile(userId);
      if (profile.id.isEmpty) return const QrScanUserNotFound();
      return QrScanFound(profile);
    } on ContactNotFoundException {
      return const QrScanUserNotFound();
    }
  }
}
