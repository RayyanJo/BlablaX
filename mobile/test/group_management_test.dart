// Fix round 3 (Instinct findings 1–2 + 4): group management wired to
// the real server endpoints, mute persisted server-side, and the admin
// screen gated by the real role from `GET /users/me`.
//
// - `DELETE /conversations/:id/participants/:userId` (remove, owner
//   only), `PATCH .../participants/:userId/role` (owner only) and
//   `PATCH /conversations/:id/mute` (caller only) are asserted at the
//   exact method + path + body the app sends (mock HTTP layer).
// - `Conversation.fromJson` reads the server's `muted` field (not the
//   never-sent `isMuted`) and the per-participant `role` objects, so
//   mute restores on open and the UI can hide owner-only actions.
// - Widget tests: the mute button calls the mute endpoint; the member
//   menu's Remove (confirmed) calls the remove endpoint; Make admin
//   calls the role endpoint. A non-owner sees no member actions.
// - Admin screen: role 'admin' opens the dashboard, role 'user' sees
//   "Admin access required" (the old hardcoded-false provider showed
//   the gate to everyone, admins included).

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/features/admin/presentation/screens/admin_screen.dart';
import 'package:blablax/features/auth/data/models/active_session.dart';
import 'package:blablax/features/auth/data/models/auth_models.dart';
import 'package:blablax/features/auth/data/repositories/auth_repository.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/data/models/starred_message.dart';
import 'package:blablax/features/chat/data/repositories/chat_repository.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/groups/presentation/screens/group_detail_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// Captures every request and answers from a per-path handler, so the
/// repository tests assert the exact method + path + body the app sends.
class _CapturingAdapter implements HttpClientAdapter {
  _CapturingAdapter(this._handler);

  final ResponseBody Function(RequestOptions options) _handler;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object value, [int status = 200]) {
  return ResponseBody.fromString(
    jsonEncode(value),
    status,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>['application/json'],
    },
  );
}

Map<String, dynamic> _groupJson({
  bool muted = false,
  List<Map<String, dynamic>>? participants,
}) {
  return <String, dynamic>{
    'id': 'g1',
    'type': 'group',
    'title': 'Test',
    'participants': participants ??
        <Map<String, dynamic>>[
          <String, dynamic>{'userId': 'u1', 'role': 'owner'},
          <String, dynamic>{'userId': 'u2', 'role': 'member'},
        ],
    'createdBy': 'u1',
    'createdAt': '2026-12-09T10:00:00.000Z',
    'updatedAt': '2026-12-09T10:00:00.000Z',
    'muted': muted,
  };
}

ChatRepositoryImpl _repository(_CapturingAdapter adapter) {
  final Dio dio = Dio()..httpClientAdapter = adapter;
  return ChatRepositoryImpl(dio);
}

void main() {
  group('Conversation.fromJson (server mute + roles)', () {
    test('reads muted and per-participant roles', () {
      final Conversation c =
          Conversation.fromJson(_groupJson(muted: true));
      expect(c.isMuted, isTrue);
      expect(c.roleOf('u1'), 'owner');
      expect(c.roleOf('u2'), 'member');
      expect(c.roleOf('unknown'), 'member');
    });

    test('muted defaults to false, isMuted kept as fallback', () {
      final Map<String, dynamic> json = _groupJson();
      json.remove('muted');
      expect(Conversation.fromJson(json).isMuted, isFalse);
      json['isMuted'] = true;
      expect(Conversation.fromJson(json).isMuted, isTrue);
    });
  });

  group('ChatRepositoryImpl group management endpoints', () {
    test('removeParticipant DELETEs /participants/:userId', () async {
      final _CapturingAdapter adapter = _CapturingAdapter(
        (RequestOptions options) => _json(_groupJson()),
      );
      final Conversation updated = await _repository(adapter)
          .removeParticipant(conversationId: 'g1', userId: 'u2');
      expect(adapter.requests, hasLength(1));
      final RequestOptions req = adapter.requests.single;
      expect(req.method, 'DELETE');
      expect(req.path, '/conversations/g1/participants/u2');
      expect(updated.id, 'g1');
    });

    test('setParticipantRole PATCHes .../role with the new role', () async {
      final _CapturingAdapter adapter = _CapturingAdapter(
        (RequestOptions options) => _json(_groupJson()),
      );
      await _repository(adapter).setParticipantRole(
        conversationId: 'g1',
        userId: 'u2',
        role: 'admin',
      );
      expect(adapter.requests, hasLength(1));
      final RequestOptions req = adapter.requests.single;
      expect(req.method, 'PATCH');
      expect(req.path, '/conversations/g1/participants/u2/role');
      expect(req.data, <String, dynamic>{'role': 'admin'});
    });

    test('setMuted PATCHes /mute and returns the server flag', () async {
      final _CapturingAdapter adapter = _CapturingAdapter(
        (RequestOptions options) => _json(
          <String, dynamic>{'conversationId': 'g1', 'muted': true},
        ),
      );
      final bool muted = await _repository(adapter).setMuted(
        conversationId: 'g1',
        muted: true,
      );
      expect(muted, isTrue);
      expect(adapter.requests, hasLength(1));
      final RequestOptions req = adapter.requests.single;
      expect(req.method, 'PATCH');
      expect(req.path, '/conversations/g1/mute');
      expect(req.data, <String, dynamic>{'muted': true});
    });
  });

  group('GroupDetailScreen wiring', () {
    late _RecordingChatRepository repository;
    late AuthNotifier authNotifier;

    Future<void> pumpGroup(
      WidgetTester tester, {
      String selfId = 'u1',
    }) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      repository = _RecordingChatRepository();
      final UserModel user = UserModel(
        id: selfId,
        displayName: selfId == 'u1' ? 'Owner' : 'Member',
        email: 'a@b.c',
        createdAt: DateTime(2026, 12, 9),
      );
      authNotifier = AuthNotifier(
        _FakeAuthRepository(),
        SecureStorageService(),
      );
      authNotifier.state = AuthState.authenticated(user);
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            conversationsProvider.overrideWith(
              () => _FakeConversationsNotifier(<Conversation>[
                Conversation(
                  id: 'g1',
                  title: 'Test',
                  isGroup: true,
                  updatedAt: DateTime(2026, 12, 9, 10, 0),
                  participantIds: const <String>['u1', 'u2'],
                  participantRoles: const <String, String>{
                    'u1': 'owner',
                    'u2': 'member',
                  },
                ),
              ]),
            ),
            chatRepositoryProvider.overrideWithValue(repository),
            authProvider.overrideWith((Ref ref) => authNotifier),
          ],
          child: const MaterialApp(
            localizationsDelegates:
                AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: GroupDetailScreen(groupId: 'g1'),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('mute button calls PATCH /mute and flips the icon',
        (WidgetTester tester) async {
      await pumpGroup(tester);
      expect(find.byKey(const Key('groupMuteButton')), findsOneWidget);
      expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);
      await tester.tap(find.byKey(const Key('groupMuteButton')));
      await tester.pump();
      expect(repository.muteCalls, <List<Object>>[
        <Object>['g1', true],
      ]);
      expect(find.byIcon(Icons.volume_off_outlined), findsOneWidget);
      expect(find.text('Muted'), findsOneWidget);
    });

    testWidgets('owner remove member confirms then calls DELETE',
        (WidgetTester tester) async {
      await pumpGroup(tester);
      await tester.tap(find.byKey(const Key('memberActions-u2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove member'));
      await tester.pumpAndSettle();
      expect(
        find.text('Remove this member from the group?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Remove member').last);
      await tester.pumpAndSettle();
      expect(repository.removeCalls, <String>['u2']);
      expect(find.text('Member removed'), findsOneWidget);
    });

    testWidgets('owner make-admin calls the role endpoint',
        (WidgetTester tester) async {
      await pumpGroup(tester);
      await tester.tap(find.byKey(const Key('memberActions-u2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Make admin'));
      await tester.pumpAndSettle();
      expect(repository.roleCalls, <List<Object>>[
        <Object>['u2', 'admin'],
      ]);
      expect(find.text('Role updated'), findsOneWidget);
    });

    testWidgets('non-owner sees no member actions',
        (WidgetTester tester) async {
      await pumpGroup(tester, selfId: 'u2');
      await tester.pump();
      expect(find.byKey(const Key('memberActions-u2')), findsNothing);
      expect(find.byKey(const Key('memberActions-u1')), findsNothing);
      expect(
        find.text('Only the group owner can remove members or change roles.'),
        findsOneWidget,
      );
    });
  });

  group('AdminScreen role gate', () {
    Future<void> pumpAdmin(WidgetTester tester, String role) async {
      final AuthNotifier authNotifier = AuthNotifier(
        _FakeAuthRepository(),
        SecureStorageService(),
      );
      authNotifier.state = AuthState.authenticated(
        UserModel(
          id: 'u1',
          displayName: 'A',
          email: 'a@b.c',
          createdAt: DateTime(2026, 12, 9),
          role: role,
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            authProvider.overrideWith((Ref ref) => authNotifier),
          ],
          child: const MaterialApp(
            localizationsDelegates:
                AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: AdminScreen(),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('admin role opens the dashboard', (WidgetTester tester) async {
      await pumpAdmin(tester, 'admin');
      expect(find.text('Admin access required'), findsNothing);
      expect(find.text('Users'), findsOneWidget);
    });

    testWidgets('plain user sees access required', (WidgetTester tester) async {
      await pumpAdmin(tester, 'user');
      expect(find.text('Admin access required'), findsOneWidget);
      expect(find.text('Users'), findsNothing);
    });
  });
}

class _FakeConversationsNotifier extends ConversationsNotifier {
  _FakeConversationsNotifier(this._conversations);

  final List<Conversation> _conversations;

  @override
  Future<List<Conversation>> build() async => _conversations;
}

/// Records group-management calls; every other method throws (the
/// screens under test never call them).
class _RecordingChatRepository implements ChatRepository {
  final List<List<Object>> muteCalls = <List<Object>>[];
  final List<String> removeCalls = <String>[];
  final List<List<Object>> roleCalls = <List<Object>>[];

  Conversation _group({bool muted = false}) => Conversation(
        id: 'g1',
        title: 'Test',
        isGroup: true,
        updatedAt: DateTime(2026, 12, 9, 10, 0),
        participantIds: const <String>['u1', 'u2'],
        participantRoles: const <String, String>{
          'u1': 'owner',
          'u2': 'member',
        },
        isMuted: muted,
      );

  @override
  Future<bool> setMuted({
    required String conversationId,
    required bool muted,
  }) async {
    muteCalls.add(<Object>[conversationId, muted]);
    return muted;
  }

  @override
  Future<Conversation> removeParticipant({
    required String conversationId,
    required String userId,
  }) async {
    removeCalls.add(userId);
    return _group();
  }

  @override
  Future<Conversation> setParticipantRole({
    required String conversationId,
    required String userId,
    required String role,
  }) async {
    roleCalls.add(<Object>[userId, role]);
    return _group();
  }

  @override
  Future<Conversation> addParticipant({
    required String conversationId,
    required String userId,
    String role = 'member',
  }) async =>
      _group();

  @override
  Future<List<Conversation>> getConversations() async => <Conversation>[_group()];

  @override
  Future<Conversation> getConversation(String conversationId) async =>
      _group();

  @override
  Future<Conversation> createConversation({
    required List<String> participantIds,
    String? title,
    bool isGroup = false,
  }) =>
      throw UnimplementedError();

  @override
  Future<List<Message>> getMessages(
    String conversationId, {
    String? before,
    int limit = 50,
  }) =>
      throw UnimplementedError();

  @override
  Future<Message> sendMessage({
    required String conversationId,
    required MessageType type,
    String? text,
    String? mediaId,
    String? replyToId,
  }) =>
      throw UnimplementedError();

  @override
  Future<List<Message>> searchMessages(String query, {int limit = 20}) =>
      throw UnimplementedError();

  @override
  Future<void> markRead({
    required String conversationId,
    required String messageId,
  }) =>
      throw UnimplementedError();

  @override
  Future<List<MessageReaction>> toggleReaction({
    required String conversationId,
    required String messageId,
    required String emoji,
  }) =>
      throw UnimplementedError();

  @override
  Future<Message> editMessage({
    required String conversationId,
    required String messageId,
    required String text,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> deleteMessage({
    required String conversationId,
    required String messageId,
  }) =>
      throw UnimplementedError();

  @override
  Future<Conversation> setDisappearing({
    required String conversationId,
    required int? seconds,
  }) =>
      throw UnimplementedError();

  @override
  Future<bool> toggleStar({
    required String conversationId,
    required String messageId,
  }) =>
      throw UnimplementedError();

  @override
  Future<StarredPage> listStarred({
    int limit = 50,
    int offset = 0,
    String? query,
  }) =>
      throw UnimplementedError();

  @override
  Future<Conversation> setArchived({
    required String conversationId,
    required bool archived,
  }) =>
      throw UnimplementedError();

  @override
  Future<List<Conversation>> listArchived() => throw UnimplementedError();

  @override
  Future<UserPresence> getPresence(String userId) =>
      throw UnimplementedError();

  @override
  Future<String> uploadMedia({
    required String filename,
    required String contentType,
    required List<int> bytes,
  }) =>
      throw UnimplementedError();

  @override
  Future<String> getMediaUrl(String mediaId) => throw UnimplementedError();

  @override
  Future<Conversation> setGroupAvatar({
    required String conversationId,
    required String mediaId,
  }) =>
      throw UnimplementedError();
}

class _FakeAuthRepository implements AuthRepository {
  @override
  Future<LoginResult> login({
    required String email,
    required String password,
  }) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> register({
    required String displayName,
    required String email,
    required String password,
  }) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> loginWithGoogle({required String idToken}) =>
      throw UnimplementedError();

  @override
  Future<void> logout({required String refreshToken}) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> refreshSession({
    required String refreshToken,
    UserModel? currentUser,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> requestTwoFactor() => throw UnimplementedError();

  @override
  Future<AuthSession> verifyTwoFactor({required String code}) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> verifyTwoFactorLogin({
    required String email,
    required String password,
    required String code,
  }) =>
      throw UnimplementedError();

  @override
  Future<UserModel> getCurrentUser() => throw UnimplementedError();

  @override
  Future<List<ActiveSession>> listSessions() => throw UnimplementedError();

  @override
  Future<void> revokeSession(String sessionId) => throw UnimplementedError();

  @override
  Future<UserModel> updateProfile({String? displayName, String? bio}) =>
      throw UnimplementedError();

  @override
  Future<UserModel> setAvatar({required String mediaId}) =>
      throw UnimplementedError();
}
