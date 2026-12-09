import 'package:dio/dio.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/features/media/data/media_uploader.dart';
import '../models/message.dart';
import '../models/starred_message.dart';

/// Chat repository. Endpoints follow the NestJS backend:
/// - `GET /conversations`, `POST /conversations`
///   (`backend/src/conversations/conversations.controller.ts`)
/// - `GET /conversations/:id/messages?limit=`, `POST /conversations/:id/messages`
/// - `POST /conversations/:id/messages/:messageId/read`
///   (`backend/src/messages/messages.controller.ts`)
/// - `POST /media/presign` (`backend/src/media/media.controller.ts`)
///
/// There is no local cache yet: every call hits the network and throws
/// [AppException] on failure. No fake conversations or messages are seeded.
/// TODO: add a local cache (drift/hive) with an offline outbox so messages
/// can be queued while offline; that is not implemented here.
abstract class ChatRepository {
  Future<List<Conversation>> getConversations();

  Future<Conversation> getConversation(String conversationId);

  Future<Conversation> createConversation({
    required List<String> participantIds,
    String? title,
    bool isGroup = false,
  });

  /// Adds a participant to a conversation (`POST /conversations/:id/participants`).
  /// Server rule (ConversationsService): owner/admin only, and only
  /// the owner may grant 'admin'.
  Future<Conversation> addParticipant({
    required String conversationId,
    required String userId,
    String role = 'member',
  });

  /// Removes a participant (`DELETE
  /// /conversations/:id/participants/:userId`). Server rule
  /// (ConversationsService.removeParticipant): owner only, and the
  /// owner cannot be removed (ownership moves only when the owner
  /// leaves). Returns the updated conversation.
  ///
  /// Default throwing implementation (same rule as
  /// [AuthRepository.verifyTwoFactorLogin]): the real implementation
  /// lives in [ChatRepositoryImpl], and test fakes implementing this
  /// interface keep compiling without stubbing it.
  Future<Conversation> removeParticipant({
    required String conversationId,
    required String userId,
  }) {
    throw const AppException('Removing a member is not available yet.');
  }

  /// Changes a participant's role (`PATCH
  /// /conversations/:id/participants/:userId/role` {"role"}).
  /// Server rule: owner only, 'member' | 'admin' ('owner' is not
  /// grantable — ownership moves only when the owner leaves).
  /// Returns the updated conversation. Default throwing implementation
  /// (see [removeParticipant]).
  Future<Conversation> setParticipantRole({
    required String conversationId,
    required String userId,
    required String role,
  }) {
    throw const AppException('Changing a role is not available yet.');
  }

  /// Mutes / unmutes a conversation for the caller only (`PATCH
  /// /conversations/:id/mute` {"muted"}). The endpoint returns
  /// `{conversationId, muted}` (migration 012) — this returns the
  /// server-confirmed flag, never a locally assumed one. Default
  /// throwing implementation (see [removeParticipant]).
  Future<bool> setMuted({
    required String conversationId,
    required bool muted,
  }) {
    throw const AppException('Muting is not available yet.');
  }

  Future<List<Message>> getMessages(
    String conversationId, {
    String? before,
    int limit = 50,
  });

  Future<Message> sendMessage({
    required String conversationId,
    required MessageType type,
    String? text,
    String? mediaId,
    String? replyToId,
  });

  /// Ranked message search (`GET /messages/search?q=` — Council
  /// proposal 1). The query is normalised on the client before sending
  /// (see `core/utils/arabic_normalize.dart`) and the server returns
  /// ranked results scoped to the caller's conversations.
  Future<List<Message>> searchMessages(String query, {int limit = 20});

  Future<void> markRead({
    required String conversationId,
    required String messageId,
  });

  /// Toggles one emoji reaction on a message
  /// (`POST /conversations/:cid/messages/:mid/reactions` {"emoji"}).
  /// Returns the message's full reaction list after the toggle.
  Future<List<MessageReaction>> toggleReaction({
    required String conversationId,
    required String messageId,
    required String emoji,
  });

  /// Edits the text of your own message (`PATCH
  /// /conversations/:cid/messages/:mid`). Returns the updated message.
  Future<Message> editMessage({
    required String conversationId,
    required String messageId,
    required String text,
  });

  /// Deletes your own message (`DELETE /conversations/:cid/messages/:mid`).
  /// The message disappears silently — the server returns only
  /// `{"deleted": true, "messageId"}` and the app shows no placeholder.
  Future<void> deleteMessage({
    required String conversationId,
    required String messageId,
  });

  /// Sets the disappearing-messages timer for a conversation (`PATCH
  /// /conversations/:cid/disappearing` {"seconds"}). `null` turns it off;
  /// 86400 = 24 hours, 604800 = 7 days, 7776000 = 90 days. Returns the
  /// updated conversation (with `disappearingSeconds`).
  Future<Conversation> setDisappearing({
    required String conversationId,
    required int? seconds,
  });

  /// Toggles the star on a message (`POST
  /// /conversations/:cid/messages/:mid/star`). Returns whether the
  /// message is starred after the toggle.
  Future<bool> toggleStar({
    required String conversationId,
    required String messageId,
  });

  /// Starred messages across all chats (`GET /starred?limit=&offset=&q=`),
  /// newest first. [query] filters server-side; null/empty returns all.
  Future<StarredPage> listStarred({
    int limit = 50,
    int offset = 0,
    String? query,
  });

  /// Archives or unarchives a conversation (`PATCH
  /// /conversations/:cid/archive` {"archived"}). Returns the updated
  /// conversation.
  Future<Conversation> setArchived({
    required String conversationId,
    required bool archived,
  });

  /// Archived conversations (`GET /conversations/archived`), same shape
  /// as the main list (with lastMessage + updatedAt).
  Future<List<Conversation>> listArchived();

  /// Presence of one user (`GET /users/:id/presence`).
  Future<UserPresence> getPresence(String userId);

  /// Requests a presigned S3 upload URL, then uploads [bytes] to it.
  /// Implemented via the shared [MediaUploader] (presign → PUT →
  /// complete). The PUT sends ONLY `Content-Type` — see
  /// [MediaUploader] for the B2 checksum-header rule.
  Future<String> uploadMedia({
    required String filename,
    required String contentType,
    required List<int> bytes,
  });

  /// Resolves a media id to a fresh presigned GET URL
  /// (`GET /media/:id/url`). Presigned URLs expire, so the result is
  /// resolved when rendering and never stored.
  Future<String> getMediaUrl(String mediaId);

  /// Sets a group's picture (`POST /conversations/:id/avatar`
  /// `{mediaId}`). Returns the updated conversation. NOTE: this path
  /// is the batch-B contract assumption — if the backend ships a
  /// different path, this 404s and must be corrected at integration.
  Future<Conversation> setGroupAvatar({
    required String conversationId,
    required String mediaId,
  });
}

class ChatRepositoryImpl implements ChatRepository {
  ChatRepositoryImpl(this._dio);

  final Dio _dio;

  @override
  Future<List<Conversation>> getConversations() async {
    try {
      final Response<List<dynamic>> res =
          await _dio.get<List<dynamic>>('/conversations');
      final List<dynamic> data = res.data ?? const <dynamic>[];
      return data
          .whereType<Map<String, dynamic>>()
          .map(Conversation.fromJson)
          .toList();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<Conversation> getConversation(String conversationId) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.get<Map<String, dynamic>>(
        '/conversations/$conversationId',
      );
      return Conversation.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<Conversation> createConversation({
    required List<String> participantIds,
    String? title,
    bool isGroup = false,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/conversations',
        data: <String, dynamic>{
          'type': isGroup ? 'group' : 'dm',
          'participantIds': participantIds,
          if (title != null) 'title': title,
        },
      );
      return Conversation.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<Conversation> addParticipant({
    required String conversationId,
    required String userId,
    String role = 'member',
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/conversations/$conversationId/participants',
        data: <String, dynamic>{'userId': userId, 'role': role},
      );
      return Conversation.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<Conversation> removeParticipant({
    required String conversationId,
    required String userId,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.delete<Map<String, dynamic>>(
        '/conversations/$conversationId/participants/$userId',
      );
      return Conversation.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<Conversation> setParticipantRole({
    required String conversationId,
    required String userId,
    required String role,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.patch<Map<String, dynamic>>(
        '/conversations/$conversationId/participants/$userId/role',
        data: <String, dynamic>{'role': role},
      );
      return Conversation.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<bool> setMuted({
    required String conversationId,
    required bool muted,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.patch<Map<String, dynamic>>(
        '/conversations/$conversationId/mute',
        data: <String, dynamic>{'muted': muted},
      );
      // The endpoint returns `{conversationId, muted}`.
      return res.data?['muted'] as bool? ?? muted;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<List<Message>> getMessages(
    String conversationId, {
    String? before,
    int limit = 50,
  }) async {
    try {
      // Cursor pagination (bug 50): `GET .../messages?limit=50`
      // returns the LATEST 50 messages in chronological order, and
      // `before=<oldest loaded message id>` returns the page before
      // it. The response stays a bare array — parsed the same way.
      // The `before` value is only sent when set, so the initial
      // load is exactly `?limit=50`.
      final Response<List<dynamic>> res =
          await _dio.get<List<dynamic>>(
        '/conversations/$conversationId/messages',
        queryParameters: <String, dynamic>{
          'limit': limit,
          if (before != null) 'before': before,
        },
      );
      final List<dynamic> data = res.data ?? const <dynamic>[];
      return data
          .whereType<Map<String, dynamic>>()
          .map(Message.fromJson)
          .toList();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<Message> sendMessage({
    required String conversationId,
    required MessageType type,
    String? text,
    String? mediaId,
    String? replyToId,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/conversations/$conversationId/messages',
        data: <String, dynamic>{
          'type': type.apiValue,
          if (text != null) 'content': text,
          if (mediaId != null) 'mediaId': mediaId,
          if (replyToId != null) 'replyToId': replyToId,
        },
      );
      return Message.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<List<Message>> searchMessages(String query, {int limit = 20}) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.get<Map<String, dynamic>>(
        '/messages/search',
        queryParameters: <String, dynamic>{'q': query, 'limit': limit},
      );
      final List<dynamic> data =
          (res.data?['results'] as List<dynamic>?) ?? const <dynamic>[];
      return data
          .whereType<Map<String, dynamic>>()
          .map(Message.fromJson)
          .toList();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<void> markRead({
    required String conversationId,
    required String messageId,
  }) async {
    try {
      await _dio.post<void>(
        '/conversations/$conversationId/messages/$messageId/read',
      );
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<List<MessageReaction>> toggleReaction({
    required String conversationId,
    required String messageId,
    required String emoji,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/conversations/$conversationId/messages/$messageId/reactions',
        data: <String, dynamic>{'emoji': emoji},
      );
      return parseReactions(res.data?['reactions']);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<Message> editMessage({
    required String conversationId,
    required String messageId,
    required String text,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.patch<Map<String, dynamic>>(
        '/conversations/$conversationId/messages/$messageId',
        data: <String, dynamic>{'content': text},
      );
      return Message.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<void> deleteMessage({
    required String conversationId,
    required String messageId,
  }) async {
    try {
      await _dio.delete<void>(
        '/conversations/$conversationId/messages/$messageId',
      );
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<Conversation> setDisappearing({
    required String conversationId,
    required int? seconds,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.patch<Map<String, dynamic>>(
        '/conversations/$conversationId/disappearing',
        data: <String, dynamic>{'seconds': seconds},
      );
      return Conversation.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<bool> toggleStar({
    required String conversationId,
    required String messageId,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/conversations/$conversationId/messages/$messageId/star',
      );
      return res.data?['starred'] as bool? ?? false;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<StarredPage> listStarred({
    int limit = 50,
    int offset = 0,
    String? query,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.get<Map<String, dynamic>>(
        '/starred',
        queryParameters: <String, dynamic>{
          'limit': limit,
          'offset': offset,
          if (query != null && query.isNotEmpty) 'q': query,
        },
      );
      return StarredPage.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<Conversation> setArchived({
    required String conversationId,
    required bool archived,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.patch<Map<String, dynamic>>(
        '/conversations/$conversationId/archive',
        data: <String, dynamic>{'archived': archived},
      );
      final Map<String, dynamic> data = res.data ?? <String, dynamic>{};
      // The endpoint returns `{conversationId, archived}`; when it
      // carries no full conversation, keep the local shape and only
      // update the flag (the caller re-reads the list anyway).
      if (data['id'] == null) {
        return Conversation(
          id: data['conversationId'] as String? ?? conversationId,
          title: '',
          isGroup: false,
          updatedAt: DateTime.now(),
          participantIds: const <String>[],
          archived: data['archived'] as bool? ?? archived,
        );
      }
      return Conversation.fromJson(data);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<List<Conversation>> listArchived() async {
    try {
      final Response<List<dynamic>> res =
          await _dio.get<List<dynamic>>('/conversations/archived');
      final List<dynamic> data = res.data ?? const <dynamic>[];
      return data
          .whereType<Map<String, dynamic>>()
          .map(Conversation.fromJson)
          .toList();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<UserPresence> getPresence(String userId) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.get<Map<String, dynamic>>('/users/$userId/presence');
      return UserPresence.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<String> uploadMedia({
    required String filename,
    required String contentType,
    required List<int> bytes,
  }) async {
    final MediaUploadResult result =
        await MediaUploader(_dio).uploadBytes(
      filename: filename,
      contentType: contentType,
      bytes: bytes,
    );
    return result.mediaId;
  }

  @override
  Future<String> getMediaUrl(String mediaId) async {
    return MediaUploader(_dio).resolveUrl(mediaId);
  }

  @override
  Future<Conversation> setGroupAvatar({
    required String conversationId,
    required String mediaId,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/conversations/$conversationId/avatar',
        data: <String, dynamic>{'mediaId': mediaId},
      );
      final Map<String, dynamic> data = res.data ?? <String, dynamic>{};
      if (data['id'] == null) {
        // The endpoint confirmed the change without returning the
        // full conversation — re-read it so the caller gets the fresh
        // avatarUrl instead of a fabricated one.
        return getConversation(conversationId);
      }
      return Conversation.fromJson(data);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  AppException _mapError(DioException e) {
    final Object? data = e.response?.data;
    Object? rawMessage;
    if (data is Map<String, dynamic>) {
      rawMessage = data['message'];
    }
    final String? serverMessage = rawMessage is List
        ? rawMessage.map((Object? v) => v.toString()).join(', ')
        : rawMessage?.toString();
    final String message =
        serverMessage ?? e.message ?? 'Something went wrong.';
    final int? status = e.response?.statusCode;
    if (status == 401 || status == 403) {
      return UnauthorizedException(message);
    }
    return AppException(message);
  }
}
