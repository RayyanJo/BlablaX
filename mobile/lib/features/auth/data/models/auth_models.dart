/// Auth data models for BlablaX.
///
/// Field names follow the NestJS backend (`backend/src/auth/`,
/// `backend/src/users/`): auth responses return `{ user, tokens }` where
/// `tokens` is `{ accessToken, refreshToken, userId }` and the user record
/// carries `id, email, displayName, avatarUrl?, role, createdAt`.
/// `isVerified` is not returned by the backend yet — it defaults to `false`
/// and is parsed only when present.
/// TODO: confirm the final backend auth response shape (expiresAt is not
/// returned by the backend today; the access TTL is 900s by default — see
/// `backend/src/config/configuration.ts`) and align this model with it.
class UserModel {
  const UserModel({
    required this.id,
    required this.displayName,
    required this.email,
    this.avatarUrl,
    this.bio,
    required this.createdAt,
    this.isVerified = false,
    this.role = 'user',
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] as String,
      displayName: (json['displayName'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      avatarUrl: json['avatarUrl'] as String?,
      bio: json['bio'] as String?,
      createdAt: json['createdAt'] == null
          ? DateTime.now()
          : DateTime.parse(json['createdAt'] as String),
      isVerified: json['isVerified'] as bool? ?? false,
      // App role from the server ('user' | 'moderator' | 'admin').
      // `GET /users/me` returns it (publicViewResolved keeps role for
      // the caller) and login/register return it in the `user` object
      // — the JWT also carries it. Absent = plain user, never admin.
      role: (json['role'] as String?) ?? 'user',
    );
  }

  final String id;
  final String displayName;
  final String email;
  final String? avatarUrl;

  /// Short self-description from `GET /users/me` (`backend/src/users/`
  /// `publicView` returns it). Null when the user never set one.
  final String? bio;
  final DateTime createdAt;
  final bool isVerified;

  /// App role from the server: 'user' | 'moderator' | 'admin'.
  /// Drives the admin screen gate (see AdminScreen). Defaults to
  /// 'user' — the app never assumes admin.
  final String role;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'displayName': displayName,
        'email': email,
        if (avatarUrl != null) 'avatarUrl': avatarUrl,
        if (bio != null) 'bio': bio,
        'createdAt': createdAt.toIso8601String(),
        'isVerified': isVerified,
        'role': role,
      };

  UserModel copyWith({
    String? id,
    String? displayName,
    String? email,
    String? avatarUrl,
    String? bio,
    DateTime? createdAt,
    bool? isVerified,
    String? role,
  }) {
    return UserModel(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bio: bio ?? this.bio,
      createdAt: createdAt ?? this.createdAt,
      isVerified: isVerified ?? this.isVerified,
      role: role ?? this.role,
    );
  }
}

class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
    required this.expiresAt,
  });

  /// Parses the backend `{ user, tokens }` envelope.
  /// `tokens` carries `accessToken` / `refreshToken` but no expiry, so
  /// [expiresAt] falls back to now + the backend default access TTL (900s)
  /// unless `expiresAt` / `expiresIn` is present in the payload.
  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> tokens =
        (json['tokens'] as Map<String, dynamic>?) ?? json;
    final Map<String, dynamic> userJson =
        (json['user'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    final int expiresInSeconds =
        (tokens['expiresIn'] as num?)?.toInt() ?? 900;
    final DateTime expiresAt = tokens['expiresAt'] != null
        ? DateTime.parse(tokens['expiresAt'] as String)
        : DateTime.now().add(Duration(seconds: expiresInSeconds));
    return AuthSession(
      accessToken: tokens['accessToken'] as String,
      refreshToken: tokens['refreshToken'] as String,
      user: UserModel.fromJson(userJson),
      expiresAt: expiresAt,
    );
  }

  final String accessToken;
  final String refreshToken;
  final UserModel user;
  final DateTime expiresAt;

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  Map<String, dynamic> toJson() => <String, dynamic>{
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'user': user.toJson(),
        'expiresAt': expiresAt.toIso8601String(),
      };

  AuthSession copyWith({
    String? accessToken,
    String? refreshToken,
    UserModel? user,
    DateTime? expiresAt,
  }) {
    return AuthSession(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      user: user ?? this.user,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }
}
