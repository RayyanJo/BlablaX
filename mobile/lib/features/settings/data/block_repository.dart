import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/network/live_dio.dart';

/// Public user view returned by `GET /users/search` and
/// `GET /users/:id/public` (backend `users.service.ts`
/// `safePublicViewResolved`): ONLY id, displayName, bio, avatarUrl —
/// never email or any other private field.
class BlockableUser {
  const BlockableUser({
    required this.id,
    required this.displayName,
    this.bio,
    this.avatarUrl,
  });

  factory BlockableUser.fromJson(Map<String, dynamic> json) {
    return BlockableUser(
      id: json['id'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      bio: json['bio'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
    );
  }

  final String id;
  final String displayName;
  final String? bio;
  final String? avatarUrl;
}

/// Users blocking, wired to the real backend contract
/// (`backend/src/users/users.controller.ts`):
///
/// - `POST /users/block` `{targetUserId, reason?}` → BlockRecord
///   `{id, blockerId, targetUserId, reason?, createdAt}`. This is the
///   endpoint the backend enforces on send / conversation creation
///   (security round) — the app never called it until now (fix round,
///   item 10).
/// - `GET /users/search?q=` → public user views, for picking who to
///   block. `GET /users/:id/public` resolves one blocked id back to a
///   name/avatar for the list.
///
/// There is NO backend endpoint to list blocked users and NO unblock
/// endpoint (verified 2026-12-09: `users.controller.ts` exposes only
/// `block` + `report`; `users.service.ts` and both repositories expose
/// only `block` + `isBlocked`). So the blocked list is the users this
/// device blocked (ids in [BlockedIdsStore], recorded only after a
/// successful POST), and the screen offers no unblock button — a local
/// "unblock" would lie, because the server-side block would stay in
/// force. Unblock needs a backend endpoint first.
class BlockRepository {
  BlockRepository(this._dio);

  final Dio _dio;

  /// Search public users by name/email (`GET /users/search?q=`).
  /// An empty query returns [] without a request (same rule as the
  /// backend — it returns [] for an empty q).
  Future<List<BlockableUser>> searchUsers(String query) async {
    if (query.trim().isEmpty) return <BlockableUser>[];
    final Response<List<dynamic>> res = await _dio.get<List<dynamic>>(
      '/users/search',
      queryParameters: <String, dynamic>{'q': query.trim()},
    );
    final List<dynamic> data = res.data ?? <dynamic>[];
    return data
        .whereType<Map<String, dynamic>>()
        .map(BlockableUser.fromJson)
        .where((BlockableUser u) => u.id.isNotEmpty)
        .toList();
  }

  /// Block a user (`POST /users/block`). Returns the created record's
  /// id. Throws the mapped [AppException] on failure (unknown user,
  /// network, …) — the caller shows it honestly instead of pretending
  /// the block worked.
  Future<String> blockUser(String targetUserId, {String? reason}) async {
    final Response<Map<String, dynamic>> res =
        await _dio.post<Map<String, dynamic>>(
      '/users/block',
      data: <String, dynamic>{
        'targetUserId': targetUserId,
        if (reason != null && reason.trim().isNotEmpty)
          'reason': reason.trim(),
      },
    );
    return res.data?['id'] as String? ?? '';
  }

  /// Public profile of one user (`GET /users/:id/public`).
  Future<BlockableUser> getPublicProfile(String userId) async {
    final Response<Map<String, dynamic>> res =
        await _dio.get<Map<String, dynamic>>('/users/$userId/public');
    return BlockableUser.fromJson(res.data ?? <String, dynamic>{});
  }
}

final blockRepositoryProvider = Provider<BlockRepository>((ref) {
  return BlockRepository(buildLiveDio());
});

/// Ids blocked from this device, persisted locally (see [BlockRepository]:
/// the backend has no list-blocked endpoint). Recorded only after a
/// successful `POST /users/block`, never optimistically.
class BlockedIdsStore {
  static const String prefsKey = 'blablax_blocked_user_ids';

  static Future<List<String>> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(prefsKey) ?? <String>[];
  }

  static Future<void> recordBlocked(String userId) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String> ids = prefs.getStringList(prefsKey) ?? <String>[];
    if (!ids.contains(userId)) {
      ids.add(userId);
      await prefs.setStringList(prefsKey, ids);
    }
  }
}
