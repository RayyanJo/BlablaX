// BlablaX QR payload — single source of truth for friend-adding codes.
//
// Format: `blablax://v1/user/<uuid>`
//   scheme  `blablax`  — only BlablaX codes are ever accepted.
//   version `v1`       — bump when the payload shape changes.
//   path    `user/<uuid>` — the user's BlablaX id (a UUID).
//
// [QrPayload.tryParse] is strict on purpose: anything that is not exactly
// this shape returns null — wrong scheme, wrong version, a non-UUID id,
// a random URL, an empty string — and it never throws, so garbage input
// from a camera scan can never crash the scanner.
class QrPayload {
  const QrPayload._();

  static const String scheme = 'blablax';
  static const String version = 'v1';

  /// Strict UUID (any version, lowercase or uppercase hex).
  static final RegExp uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  /// Encodes a user id as a BlablaX QR payload.
  static String encode(String userId) => '$scheme://$version/user/$userId';

  /// Returns the user id when [raw] is a valid BlablaX QR payload,
  /// otherwise null. Never throws.
  static String? tryParse(String? raw) {
    final String input = (raw ?? '').trim();
    if (input.isEmpty) return null;
    Uri uri;
    try {
      uri = Uri.parse(input);
    } catch (_) {
      return null;
    }
    if (uri.scheme != scheme) return null;
    // `blablax://v1/user/<uuid>`: the host is the version, the path
    // segments are [user, <uuid>]. Anything else (extra segments,
    // query, fragment, a different host) is not a BlablaX code.
    if (uri.host != version) return null;
    if (uri.hasQuery || uri.hasFragment) return null;
    if (uri.pathSegments.length != 2) return null;
    if (uri.pathSegments[0] != 'user') return null;
    final String userId = uri.pathSegments[1];
    if (!uuidPattern.hasMatch(userId)) return null;
    return userId;
  }

  /// Accepts either a full `blablax://v1/user/<uuid>` payload or a bare
  /// UUID (for the "enter a BlablaX ID" flow). Returns the user id, or
  /// null when the input is neither. Never throws.
  static String? tryParseUserIdOrId(String? raw) {
    final String? fromPayload = tryParse(raw);
    if (fromPayload != null) return fromPayload;
    final String input = (raw ?? '').trim();
    if (uuidPattern.hasMatch(input)) return input;
    return null;
  }
}
