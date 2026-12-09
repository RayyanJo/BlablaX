import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/network/socket_service.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/data/models/starred_message.dart';
import 'package:blablax/features/chat/data/repositories/chat_repository.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/chat/presentation/providers/realtime_chat.dart';
import 'package:blablax/features/chat/presentation/widgets/connection_status_banner.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// Records socket emits instead of talking to a server. Starts
/// connected: the service under test joins/leaves against this fake.
class _FakeSocketService extends SocketService {
  final List<(String, dynamic)> emitted = <(String, dynamic)>[];
  final StreamController<SocketConnectionState> _states =
      StreamController<SocketConnectionState>.broadcast();
  bool _connected = false;

  @override
  bool get isConnected => _connected;

  @override
  Stream<SocketConnectionState> get connectionState => _states.stream;

  @override
  Future<void> connect() async {
    _connected = true;
  }

  @override
  void emit(String event, [dynamic data]) {
    emitted.add((event, data));
  }

  @override
  void on(String event, void Function(dynamic data) handler) {}

  void simulateDisconnect() {
    _connected = false;
    _states.add(SocketConnectionState.disconnected);
  }

  void simulateReconnect() {
    _connected = true;
    _states.add(SocketConnectionState.connected);
  }

  void disposeFake() {
    unawaited(_states.close());
  }
}

/// Counts REST reads; every other call is untested here and throws.
class _CountingChatRepository implements ChatRepository {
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

  int getMessagesCalls = 0;
  int getConversationsCalls = 0;

  @override
  Future<List<Conversation>> getConversations() async {
    getConversationsCalls++;
    return const <Conversation>[];
  }

  @override
  Future<List<Message>> getMessages(
    String conversationId, {
    String? before,
    int limit = 50,
  }) async {
    getMessagesCalls++;
    return const <Message>[];
  }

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

Future<void> _pumpBanner(
  WidgetTester tester,
  SocketConnectionState state, {
  bool polling = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        socketConnectionStateProvider.overrideWith((ref) => state),
        socketPollingProvider.overrideWith((ref) => polling),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: Scaffold(body: ConnectionStatusBanner()),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('SocketService misconfiguration', () {
    test('connect() with no real WS URL reports misconfigured and dials nothing',
        () async {
      // No .env is loaded in tests, so BLABLAX_WS_URL is absent and
      // the placeholder host must never be dialled.
      final SocketService service = SocketService();
      final List<SocketConnectionState> seen = <SocketConnectionState>[];
      final StreamSubscription<SocketConnectionState> sub =
          service.connectionState.listen(seen.add);

      await service.connect();

      expect(service.currentState, SocketConnectionState.misconfigured);
      expect(service.isConnected, isFalse);
      expect(seen, contains(SocketConnectionState.misconfigured));
      await sub.cancel();
      service.dispose();
    });
  });

  group('REST polling fallback', () {
    test('polls the open conversation and the list while the socket is down',
        () {
      fakeAsync((FakeAsync async) {
        final _FakeSocketService socket = _FakeSocketService();
        final _CountingChatRepository repository = _CountingChatRepository();
        final ProviderContainer container = ProviderContainer(
          overrides: <Override>[
            socketServiceProvider.overrideWithValue(socket),
            chatRepositoryProvider.overrideWithValue(repository),
            realtimeChatProvider.overrideWith(
              (Ref ref) => RealtimeChatService(
                ref,
                pollInterval: const Duration(seconds: 1),
              ),
            ),
          ],
        );
        final RealtimeChatService service =
            container.read(realtimeChatProvider);
        try {
          service.openConversation('c-1', currentUserId: 'u-1');
          async.flushMicrotasks();
          expect(service.joinedConversationId, 'c-1');

          // Connected: no polling at all.
          async.elapse(const Duration(seconds: 2));
          async.flushMicrotasks();
          expect(service.isPolling, isFalse);
          expect(repository.getMessagesCalls, 0);
          expect(repository.getConversationsCalls, 0);

          // Socket drops: polling starts and refreshes both lists.
          socket.simulateDisconnect();
          async.flushMicrotasks();
          expect(service.isPolling, isTrue);
          final int messagesBefore = repository.getMessagesCalls;
          final int conversationsBefore = repository.getConversationsCalls;
          async.elapse(const Duration(seconds: 1));
          async.flushMicrotasks();
          expect(repository.getMessagesCalls, greaterThan(messagesBefore));
          expect(
            repository.getConversationsCalls,
            greaterThan(conversationsBefore),
          );

          // Reconnect: polling stops and no further REST reads happen.
          final int messagesAtReconnect = repository.getMessagesCalls;
          socket.simulateReconnect();
          async.flushMicrotasks();
          expect(service.isPolling, isFalse);
          async.elapse(const Duration(seconds: 2));
          async.flushMicrotasks();
          expect(repository.getMessagesCalls, messagesAtReconnect);
        } finally {
          service.dispose();
          container.dispose();
          socket.disposeFake();
        }
      });
    });
  });

  group('ConnectionStatusBanner', () {
    testWidgets('shows "Connecting…" while connecting', (WidgetTester tester) async {
      await _pumpBanner(tester, SocketConnectionState.connecting);
      expect(find.text('Connecting to live updates…'), findsOneWidget);
    });

    testWidgets('shows the not-configured message when misconfigured',
        (WidgetTester tester) async {
      await _pumpBanner(tester, SocketConnectionState.misconfigured);
      expect(
        find.text('Live updates are not set up — showing server data'),
        findsOneWidget,
      );
    });

    testWidgets('shows the lost-connection message while polling',
        (WidgetTester tester) async {
      await _pumpBanner(
        tester,
        SocketConnectionState.disconnected,
        polling: true,
      );
      expect(
        find.text('Connection lost — refreshing from the server'),
        findsOneWidget,
      );
    });

    testWidgets('hidden while connected', (WidgetTester tester) async {
      await _pumpBanner(tester, SocketConnectionState.connected);
      expect(find.text('Connecting to live updates…'), findsNothing);
      expect(
        find.text('Connection lost — refreshing from the server'),
        findsNothing,
      );
      expect(
        find.text('Live updates are not set up — showing server data'),
        findsNothing,
      );
    });

    testWidgets('hidden before any connection was attempted',
        (WidgetTester tester) async {
      await _pumpBanner(tester, SocketConnectionState.disconnected);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Connecting to live updates…'), findsNothing);
      expect(
        find.text('Connection lost — refreshing from the server'),
        findsNothing,
      );
    });
  });
}
