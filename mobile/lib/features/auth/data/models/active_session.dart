/// One active login session (`GET /auth/sessions`, reliability round,
/// item 11). The backend caps sessions at 5 and ends the oldest one
/// automatically when a new sign-in exceeds the cap; [current] marks
/// the session this device is using right now.
///
/// Named [ActiveSession] (not `Session`) because `AuthSession` in
/// `auth_models.dart` already means the login token pair.
class ActiveSession {
  const ActiveSession({
    required this.id,
    required this.createdAt,
    required this.lastUsedAt,
    required this.current,
    required this.userAgent,
    required this.ip,
  });

  factory ActiveSession.fromJson(Map<String, dynamic> json) {
    return ActiveSession(
      id: json['id'] as String? ?? '',
      createdAt: json['createdAt'] is String
          ? DateTime.tryParse(json['createdAt'] as String)
          : null,
      lastUsedAt: json['lastUsedAt'] is String
          ? DateTime.tryParse(json['lastUsedAt'] as String)
          : null,
      current: json['current'] as bool? ?? false,
      userAgent: json['userAgent'] as String? ?? '',
      ip: json['ip'] as String? ?? '',
    );
  }

  final String id;

  /// When the session was created (null when the server sent no usable
  /// timestamp — the UI shows no date rather than a fabricated one).
  final DateTime? createdAt;

  /// When the session was last used (same null rule as [createdAt]).
  final DateTime? lastUsedAt;

  /// True for the session this device is using right now. It cannot
  /// be revoked from here (the backend answers 400) — the UI offers
  /// no End button for it.
  final bool current;

  /// Device / client description from the sign-in (may be empty).
  final String userAgent;

  /// Last-seen IP address (may be empty).
  final String ip;
}
