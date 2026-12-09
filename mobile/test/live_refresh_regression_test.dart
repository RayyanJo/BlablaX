// Live-refresh regression tests (fix round 2, item 1).
//
// ROOT CAUSE (proven by code reading + the socket_io_client source):
// RealtimeChatService.ensureConnected() registered the socket event
// handlers (`message:new`, `message:edited`, …) BEFORE SocketService
// .connect() created the socket — and SocketService.on() is
// `_socket?.on(…)` , a silent no-op while `_socket` is null. Every
// handler was dropped on the first chat open, and a once-only flag
// prevented any later re-registration. The room join still worked (it
// runs after connect, when the socket exists), so the server treated
// the user as "viewing" the chat and suppressed its pushes — while the
// client had no listener for the `message:new` events the server kept
// sending into the room. An incoming message therefore never rendered
// until exit/re-enter refetched via REST. The polling fallback never
// saved it either: it only runs while the socket is down, and the
// socket was connected.
//
// These tests drive the REAL RealtimeChatService against a fake socket
// that faithfully reproduces the real SocketService's contract —
// `on()` is a no-op until connect() "creates" the socket, and a later
// connect() makes a FRESH socket whose handlers start empty — so they
// FAIL on the old code (no handler is ever registered) and PASS on the
// fix (handlers attach after every connect, and on every 'connected'
// event). The earlier round's fake (`on() {}` that never recorded
// anything) could not catch this: it masked the dropped registration.
//
// The widget tests prove the message RENDERS in the already-open chat
// with no navigation at all — just a pump after the simulated event.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/network/socket_service.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/features/auth/data/models/active_session.dart';
import 'package:blablax/features/auth/data/models/auth_models.dart';
import 'package:blablax/features/auth/data/repositories/auth_repository.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/data/models/starred_message.dart';
import 'package:blablax/features/chat/data/repositories/chat_repository.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/chat/presentation/providers/realtime_chat.dart';
import 'package:blablax/features/chat/presentation/screens/chat_screen.dart';
import 'package:blablax/features/settings/data/sound_service.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

// ---- Fake socket: faithful to the real SocketService contract ----

class _FaithfulFakeSocketService extends SocketService {
  final List<(String, dynamic)> emitted = <(String, dynamic)>[];
  final StreamController<SocketConnectionState> _states =
      StreamController<SocketConnectionState>.broadcast();
  final Map<String, void Function(dynamic)> _handlers =
      <String, void Function(dynamic)>{};
  bool _socketExists = false;
  bool _connected = false;

  @override
  bool get isConnected => _connected;

  @override
  Stream<SocketConnectionState> get connectionState => _states.stream;

  /// Faithful to the real SocketService.connect(): creates the socket
  /// (a fresh instance — handlers registered on a previous instance do
  /// not carry over) and completes the handshake.
  @override
  Future<void> connect() async {
    if (_connected) return;
    _socketExists = true;
    _handlers.clear();
    _connected = true;
    _states.add(SocketConnectionState.connected);
  }

  /// Faithful to the real SocketService.on(): `_socket?.on(…)` — a
  /// silent no-op while no socket exists yet.
  @override
  void on(String event, void Function(dynamic data) handler) {
    if (!_socketExists) return;
    _handlers[event] = handler;
  }

  @override
  void off(String event, [void Function(dynamic data)? handler]) {
    _handlers.remove(event);
  }

  @override
  void emit(String event, [dynamic data]) {
    emitted.add((event, data));
  }

  /// Drives a connection-state change as the real socket would. A
  /// disconnect drops the socket: a later connect() makes a new one
  /// with an empty handler registry.
  void simulateState(SocketConnectionState state) {
    if (state == SocketConnectionState.disconnected ||
        state == SocketConnectionState.error) {
      _connected = false;
      _socketExists = false;
      _handlers.clear();
    }
    if (state == SocketConnectionState.connected) _connected = true;
    _states.add(state);
  }

  /// Delivers an event as if the server had sent it into the joined
  /// room. Returns false when no handler is registered — i.e. the
  /// client silently drops the event (the old-code behaviour).
  bool simulateEvent(String event, dynamic data) {
    final void Function(dynamic)? handler = _handlers[event];
    if (handler == null) return false;
    handler(data);
    return true;
  }

  List<String> get eventNames =>
      emitted.map((e) => e.$1).toList(growable: false);

  void disposeFake() {
    unawaited(_states.close());
  }
}

// ---- Fake repository (same shape as notification_tap_fix_test) ----

class _FakeChatRepository implements ChatRepository {
  @override
  Future<Conversation> removeParticipant({
    required String conversationId,
    required String userId,
  }) =>
      throw UnimplementedError();

  @override
  Future<Conversation> setParticipantRole({
    required String conversationId,
    required String userId,
    required String role,
  }) =>
      throw UnimplementedError();

  @override
  Future<bool> setMuted({
    required String conversationId,
    required bool muted,
  }) =>
      throw UnimplementedError();

  List<Message> messages = <Message>[];
  List<Conversation> conversations = <Conversation>[];
  List<StarredMessage> starred = <StarredMessage>[];

  @override
  Future<List<Conversation>> getConversations() async =>
      List<Conversation>.of(conversations);

  @override
  Future<Conversation> getConversation(String conversationId) =>
      throw UnimplementedError();

  @override
  Future<Conversation> createConversation({
    required List<String> participantIds,
    String? title,
    bool isGroup = false,
  }) =>
      throw UnimplementedError();

  @override
  Future<Conversation> addParticipant({
    required String conversationId,
    required String userId,
    String role = 'member',
  }) =>
      throw UnimplementedError();

  @override
  Future<List<Message>> getMessages(
    String conversationId, {
    String? before,
    int limit = 50,
  }) async =>
      List<Message>.of(messages);

  @override
  Future<Message> sendMessage({
    required String conversationId,
    required MessageType type,
    String? text,
    String? mediaId,
    String? replyToId,
  }) async =>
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
  }) async =>
      StarredPage(items: List<StarredMessage>.of(starred), total: starred.length);

  @override
  Future<Conversation> setArchived({
    required String conversationId,
    required bool archived,
  }) =>
      throw UnimplementedError();

  @override
  Future<List<Conversation>> listArchived() async =>
      const <Conversation>[];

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
  Future<UserModel> updateProfile({String? displayName, String? bio}) =>
      throw UnimplementedError();

  @override
  Future<UserModel> setAvatar({required String mediaId}) =>
      throw UnimplementedError();

  @override
  Future<List<ActiveSession>> listSessions() => throw UnimplementedError();

  @override
  Future<void> revokeSession(String sessionId) => throw UnimplementedError();
}

/// Records sound plays without touching platform audio.
class _RecordingSoundPlayer implements SoundPlayer {
  final List<String> played = <String>[];

  @override
  Future<void> play(String asset) async {
    played.add(asset);
  }
}

Conversation _conversation(String id, String title) => Conversation(
      id: id,
      title: title,
      isGroup: false,
      updatedAt: DateTime(2026, 12, 3, 10, 0),
      participantIds: const <String>['u1', 'u2'],
    );

Message _message(String id, String conversationId, String text) => Message(
      id: id,
      conversationId: conversationId,
      senderId: 'u2',
      type: MessageType.text,
      text: text,
      createdAt: DateTime(2026, 12, 3, 10, 0),
    );

/// A `message:new` payload exactly as the backend emits it into the
/// room (see backend/src/realtime/realtime.gateway.ts: the enriched
/// message object, `conversationId` included).
Map<String, dynamic> _incomingMessageJson(
  String id,
  String text, {
  String senderId = 'u2',
  bool isAiReply = false,
}) =>
    <String, dynamic>{
      'id': id,
      'conversationId': 'c1',
      'senderId': senderId,
      'type': 'text',
      'content': text,
      'createdAt': DateTime(2026, 12, 9, 18, 30).toIso8601String(),
      'status': 'sent',
      if (isAiReply) 'isAiReply': true,
    };

AuthNotifier _authenticatedAuthNotifier() {
  final AuthNotifier notifier =
      AuthNotifier(_FakeAuthRepository(), SecureStorageService());
  notifier.state = AuthState.authenticated(
    UserModel(
      id: 'u1',
      displayName: 'Me',
      email: 'me@blablax.local',
      createdAt: DateTime(2026, 12, 3),
    ),
  );
  return notifier;
}

/// Bounded pumps instead of pumpAndSettle: animations repeat forever, so
/// pumpAndSettle never settles on screens with a typing indicator.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('live refresh in the open conversation (item 1)', () {
    late _FaithfulFakeSocketService socket;
    late _FakeChatRepository repository;
    late _RecordingSoundPlayer soundPlayer;
    late ProviderContainer container;

    Future<void> pumpChat(WidgetTester tester) async {
      socket = _FaithfulFakeSocketService();
      addTearDown(socket.disposeFake);
      repository = _FakeChatRepository()
        ..conversations = <Conversation>[_conversation('c1', 'Chat One')]
        ..messages = <Message>[_message('m1', 'c1', 'hello world')];
      soundPlayer = _RecordingSoundPlayer();
      container = ProviderContainer(
        overrides: <Override>[
          socketServiceProvider.overrideWithValue(socket),
          chatRepositoryProvider.overrideWithValue(repository),
          soundServiceProvider.overrideWithValue(
            AppSoundService(
              player: soundPlayer,
              isEnabled: () => true,
            ),
          ),
          authProvider.overrideWith(
            (Ref ref) => _authenticatedAuthNotifier(),
          ),
        ],
      );
      addTearDown(() {
        container.read(realtimeChatProvider).dispose();
        container.dispose();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates:
                AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: ChatScreen(conversationId: 'c1'),
          ),
        ),
      );
      await _settle(tester);
    }

    testWidgets('incoming message renders live in the open DM',
        (WidgetTester tester) async {
      await pumpChat(tester);
      expect(find.text('hello world'), findsOneWidget);
      expect(socket.eventNames, contains('conversation:join'));

      // The server delivers the message into the joined room while the
      // chat is open — no navigation, no re-enter, just the event.
      final bool delivered = socket.simulateEvent(
        'message:new',
        _incomingMessageJson('m2', 'reply from Demo'),
      );
      expect(
        delivered,
        isTrue,
        reason: 'a message:new handler must be registered on the live '
            'socket — on the old code every handler was dropped before '
            'connect() created the socket',
      );
      await tester.pump();

      expect(find.text('reply from Demo'), findsOneWidget);
      expect(find.text('hello world'), findsOneWidget);
      // And it landed in the provider list the UI reads.
      expect(
        container
            .read(messagesProvider('c1'))
            .valueOrNull
            ?.map((Message m) => m.id),
        contains('m2'),
      );
      // No received ding while the conversation is open on screen.
      expect(soundPlayer.played, isEmpty);
    });

    testWidgets('@AI reply renders live in the open DM',
        (WidgetTester tester) async {
      await pumpChat(tester);

      // The @AI answer arrives server-side seconds after the question
      // as a normal message:new into the room (Ibrahim, 2026-12-09:
      // server had it at 14:45:33Z, his phone only showed it after
      // exit/re-enter). It must render in the open chat the same way.
      final bool delivered = socket.simulateEvent(
        'message:new',
        _incomingMessageJson(
          'm-ai',
          'The answer is 42',
          senderId: 'ai@blablax.local',
          isAiReply: true,
        ),
      );
      expect(delivered, isTrue);
      await tester.pump();

      expect(find.text('The answer is 42'), findsOneWidget);
    });

    testWidgets('live refresh survives a socket drop and reconnect',
        (WidgetTester tester) async {
      await pumpChat(tester);
      expect(socket.eventNames, contains('conversation:join'));

      // The socket drops (network blip, server restart): the room is
      // gone and the socket object is replaced on the next connect.
      socket.simulateState(SocketConnectionState.disconnected);
      await tester.pump();

      // The screen re-opens the conversation as it does on resume and
      // on coming back from a pushed chat: a fresh socket is created.
      await container
          .read(realtimeChatProvider)
          .openConversation('c1', currentUserId: 'u1');
      await _settle(tester);
      expect(socket.eventNames, contains('conversation:join'));

      final bool delivered = socket.simulateEvent(
        'message:new',
        _incomingMessageJson('m3', 'after reconnect'),
      );
      expect(
        delivered,
        isTrue,
        reason: 'handlers must be re-attached to the new socket — the '
            'old code never re-registered them after the first open',
      );
      await tester.pump();

      expect(find.text('after reconnect'), findsOneWidget);
    });

    testWidgets('edited and deleted messages apply live too',
        (WidgetTester tester) async {
      await pumpChat(tester);

      final bool editDelivered = socket.simulateEvent(
        'message:edited',
        _incomingMessageJson('m1', 'hello world (edited)'),
      );
      expect(editDelivered, isTrue);
      await tester.pump();
      expect(find.text('hello world (edited)'), findsOneWidget);

      final bool deleteDelivered = socket.simulateEvent(
        'message:deleted',
        <String, dynamic>{
          'conversationId': 'c1',
          'messageId': 'm1',
        },
      );
      expect(deleteDelivered, isTrue);
      await tester.pump();
      expect(find.text('hello world (edited)'), findsNothing);
    });
  });
}
