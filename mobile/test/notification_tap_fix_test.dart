import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/network/socket_service.dart';
import 'package:blablax/core/notifications/foreground_push_banner.dart';
import 'package:blablax/core/notifications/push_notification_service.dart';
import 'package:blablax/core/router/app_router.dart';
import 'package:blablax/core/router/auth_state.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/features/ai/data/models/ai_models.dart';
import 'package:blablax/features/ai/data/repositories/ai_repository.dart';
import 'package:blablax/features/ai/presentation/providers/ai_provider.dart';
import 'package:blablax/features/auth/data/models/auth_models.dart';
import 'package:blablax/features/auth/data/models/active_session.dart';
import 'package:blablax/features/auth/data/repositories/auth_repository.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/auth/presentation/screens/splash_screen.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/data/models/starred_message.dart';
import 'package:blablax/features/chat/data/repositories/chat_repository.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/chat/presentation/providers/realtime_chat.dart';
import 'package:blablax/features/chat/presentation/screens/chat_screen.dart';
import 'package:blablax/features/media/data/my_media_repository.dart';
import 'package:blablax/features/media/data/stories_repository.dart';
import 'package:blablax/features/media/presentation/providers/media_providers.dart';
import 'package:blablax/features/settings/data/notification_preferences.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/main.dart' as app_main;

/// Notification tap + background suppression (Ibrahim, 2026-12-09 ~01:30):
/// (1) tapping a system notification did NOT open the chat;
/// (2) backgrounding the app while a chat is open must NOT suppress the
/// push for that chat — suppression applies only while the app is in
/// the foreground AND that conversation is on screen.

RemoteMessage _tapMessage({String? conversationId, String? messageId}) {
  return RemoteMessage(
    data: <String, dynamic>{
      if (conversationId != null) 'conversationId': conversationId,
      if (messageId != null) 'messageId': messageId,
      'type': 'message',
    },
    notification: const RemoteNotification(
      title: 'Demo',
      body: 'Hello from the test group',
    ),
  );
}

/// Bounded pumps instead of pumpAndSettle: animations repeat forever, so
/// pumpAndSettle never settles on screens with a typing indicator.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The tap-to-chat wiring, exactly as in main.dart: open the conversation,
/// and scroll to the tapped message when the payload carried one.
void _wireTapRouting(GoRouter router) {
  PushNotificationService.onOpenConversation =
      (String conversationId, String? messageId) {
    final Uri location = messageId == null
        ? Uri(path: '/chat/$conversationId')
        : Uri(
            path: '/chat/$conversationId',
            queryParameters: <String, String>{'messageId': messageId},
          );
    router.push(location.toString());
  };
}

// ---- Fakes (same shapes as nav_restructure_test) --------------------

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

  /// Drives a connection-state change as the real socket would, so
  /// tests can put the socket through a drop / reconnect while the
  /// chat stays open.
  void simulateState(SocketConnectionState state) {
    if (state == SocketConnectionState.disconnected ||
        state == SocketConnectionState.error) {
      _connected = false;
    }
    if (state == SocketConnectionState.connected) _connected = true;
    _states.add(state);
  }

  List<String> get eventNames =>
      emitted.map((e) => e.$1).toList(growable: false);

  void disposeFake() {
    unawaited(_states.close());
  }
}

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

class _FakeAiRepository implements AiRepository {
  @override
  Future<List<AiModel>> listModels() async => const <AiModel>[];

  @override
  Future<List<AiAgent>> listAgents() async => const <AiAgent>[];

  @override
  Future<AiAgent> getAgent(String agentId) => throw UnimplementedError();

  @override
  Future<AiAgent> createAgent(AiAgent agent) => throw UnimplementedError();

  @override
  Future<AiAgent> updateAgent(AiAgent agent) => throw UnimplementedError();

  @override
  Future<void> deleteAgent(String agentId) => throw UnimplementedError();

  @override
  Stream<AiChatChunk> sendChatMessage({
    required String modelId,
    required List<AiChatMessage> history,
    String? agentId,
  }) =>
      throw UnimplementedError();

  @override
  Future<AiUsage> getUsage() async =>
      const AiUsage(tokensUsed: 0, quota: 1000, costEstimate: 0);

  @override
  Future<GeneratedImage> generateImage({
    required String prompt,
    required AiImageSize size,
  }) =>
      throw UnimplementedError();
}

class _FakeNotificationPreferencesRepository
    implements NotificationPreferencesRepository {
  @override
  Future<NotificationPreferences> getPreferences() async =>
      const NotificationPreferences(
        messages: true,
        groups: true,
        calls: true,
        mentions: true,
      );

  @override
  Future<NotificationPreferences> updateMessagePreferences({
    required bool enabled,
  }) async =>
      NotificationPreferences(
        messages: enabled,
        groups: enabled,
        calls: true,
        mentions: true,
      );
}

class _EmptyStoriesFeed extends StoriesFeedNotifier {
  @override
  Future<List<StoryFeedGroup>> build() async => const <StoryFeedGroup>[];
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

AuthNotifier _signedOutAuthNotifier() =>
    AuthNotifier(_FakeAuthRepository(), SecureStorageService());

void _signIn(AuthNotifier notifier) {
  notifier.state = AuthState.authenticated(
    UserModel(
      id: 'u1',
      displayName: 'Me',
      email: 'me@blablax.local',
      createdAt: DateTime(2026, 12, 3),
    ),
  );
}

AuthNotifier _authenticatedAuthNotifier() {
  final AuthNotifier notifier = _signedOutAuthNotifier();
  // No session restore in tests: report the signed-in user directly.
  // The constructor listener flips the router's authState flag, exactly
  // as a real restore would.
  _signIn(notifier);
  return notifier;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PushNotificationService.resetForTest();
  });

  tearDown(() {
    PushNotificationService.resetForTest();
    authState.value = false;
  });

  group('handleNotificationTap carries the message id', () {
    test('background tap opens the conversation AND the message', () {
      final List<(String, String?)> opened = <(String, String?)>[];
      PushNotificationService.onOpenConversation =
          (String id, String? messageId) => opened.add((id, messageId));

      PushNotificationService.handleNotificationTap(
        _tapMessage(conversationId: 'c-9', messageId: 'm-1'),
      );

      expect(opened, <(String, String?)>[('c-9', 'm-1')]);
    });

    test('background tap without a message id still opens the chat', () {
      final List<(String, String?)> opened = <(String, String?)>[];
      PushNotificationService.onOpenConversation =
          (String id, String? messageId) => opened.add((id, messageId));

      PushNotificationService.handleNotificationTap(
        _tapMessage(conversationId: 'c-9'),
      );

      expect(opened, <(String, String?)>[('c-9', null)]);
    });

    test('pushMessageId reads the message id from the payload', () {
      expect(
        pushMessageId(<String, dynamic>{
          'conversationId': 'c-9',
          'messageId': 'm-1',
          'type': 'message',
        }),
        'm-1',
      );
      expect(pushMessageId(<String, dynamic>{}), isNull);
      expect(
        pushMessageId(<String, dynamic>{'messageId': ''}),
        isNull,
      );
    });
  });

  group('terminated-launch tap: stash is kept until the app can land', () {
    test('unauthenticated drain does NOT consume the stash', () {
      final List<(String, String?)> opened = <(String, String?)>[];
      PushNotificationService.onOpenConversation =
          (String id, String? messageId) => opened.add((id, messageId));
      PushNotificationService.handleTerminatedLaunchMessage(
        _tapMessage(conversationId: 'c-5', messageId: 'm-7'),
      );
      expect(PushNotificationService.hasPendingNotificationTap, isTrue);

      // The old code drained here unconditionally: the router (still at
      // /splash, authState false) redirected to /login and the tap was
      // lost forever. The gate must hold the stash instead.
      expect(
        PushNotificationService.deliverPendingNotificationTapIfReady(
          isAuthenticated: false,
          currentLocation: '/splash',
        ),
        isFalse,
      );
      expect(opened, isEmpty);
      expect(PushNotificationService.hasPendingNotificationTap, isTrue);

      // Once signed in and past the splash, the same stash delivers.
      expect(
        PushNotificationService.deliverPendingNotificationTapIfReady(
          isAuthenticated: true,
          currentLocation: '/',
        ),
        isTrue,
      );
      expect(opened, <(String, String?)>[('c-5', 'm-7')]);
      expect(PushNotificationService.hasPendingNotificationTap, isFalse);

      // Consumed: a second deliver navigates nowhere.
      expect(
        PushNotificationService.deliverPendingNotificationTapIfReady(
          isAuthenticated: true,
          currentLocation: '/',
        ),
        isFalse,
      );
      expect(opened, <(String, String?)>[('c-5', 'm-7')]);
    });

    test('authenticated but still on /splash does NOT consume the stash',
        () {
      final List<(String, String?)> opened = <(String, String?)>[];
      PushNotificationService.onOpenConversation =
          (String id, String? messageId) => opened.add((id, messageId));
      PushNotificationService.handleTerminatedLaunchMessage(
        _tapMessage(conversationId: 'c-5', messageId: 'm-7'),
      );

      // Splash's own go('/') would wipe a push issued now, so the drain
      // must wait until the router has left /splash.
      expect(
        PushNotificationService.deliverPendingNotificationTapIfReady(
          isAuthenticated: true,
          currentLocation: '/splash',
        ),
        isFalse,
      );
      expect(opened, isEmpty);
      expect(PushNotificationService.hasPendingNotificationTap, isTrue);

      expect(
        PushNotificationService.deliverPendingNotificationTapIfReady(
          isAuthenticated: true,
          currentLocation: '/',
        ),
        isTrue,
      );
      expect(opened, <(String, String?)>[('c-5', 'm-7')]);
    });

    test('nothing stashed delivers nothing', () {
      expect(
        PushNotificationService.deliverPendingNotificationTapIfReady(
          isAuthenticated: true,
          currentLocation: '/',
        ),
        isFalse,
      );
    });
  });

  group('backgrounding a chat lifts the suppression (bug 2)', () {
    late _FakeSocketService socket;
    late _FakeChatRepository repository;

    Future<void> pumpChat(WidgetTester tester) async {
      socket = _FakeSocketService();
      addTearDown(socket.disposeFake);
      repository = _FakeChatRepository()
        ..conversations = <Conversation>[_conversation('c1', 'Chat One')]
        ..messages = <Message>[_message('m1', 'c1', 'hello world')];
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            socketServiceProvider.overrideWithValue(socket),
            chatRepositoryProvider.overrideWithValue(repository),
            authProvider.overrideWith(
              (Ref ref) => _authenticatedAuthNotifier(),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates:
                AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            scaffoldMessengerKey: rootScaffoldMessengerKey,
            builder: (BuildContext context, Widget? child) {
              return Overlay(
                key: rootOverlayKey,
                initialEntries: <OverlayEntry>[
                  OverlayEntry(
                    builder: (BuildContext context) =>
                        child ?? const SizedBox.shrink(),
                  ),
                ],
              );
            },
            home: const ChatScreen(conversationId: 'c1'),
          ),
        ),
      );
      await _settle(tester);
    }

    testWidgets('open chat joins the room and suppresses its banner',
        (WidgetTester tester) async {
      await pumpChat(tester);

      expect(socket.eventNames, contains('conversation:join'));
      PushNotificationService.showForegroundMessage(
        _tapMessage(conversationId: 'c1'),
      );
      await tester.pump();
      expect(find.byType(ForegroundPushBanner), findsNothing);
    });

    testWidgets(
        'backgrounding leaves the room so the push is no longer suppressed',
        (WidgetTester tester) async {
      await pumpChat(tester);
      expect(socket.eventNames, contains('conversation:join'));
      expect(PushNotificationService.openConversationId, 'c1');

      // Home button / lock screen: the chat stays on screen underneath,
      // but the server must stop treating the user as "viewing" it.
      WidgetsBinding.instance
          .handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();

      expect(
        socket.emitted
            .where((e) => e.$1 == 'conversation:leave')
            .map((e) => (e.$2 as Map<String, dynamic>)['conversationId'])
            .toList(),
        contains('c1'),
      );
      // The in-app suppression lifts with it: the open conversation is
      // forgotten, so the suppression predicate no longer swallows a
      // push for this chat. (No banner is asserted here: overlay
      // inserts made while the test binding reports `paused` do not
      // build until the lifecycle returns to `resumed` — a harness
      // quirk, and in production a foreground push never arrives
      // while the app is paused anyway.)
      expect(PushNotificationService.openConversationId, isNull);
      expect(
        shouldSuppressForegroundPush(
          conversationId: 'c1',
          openConversationId: PushNotificationService.openConversationId,
        ),
        isFalse,
      );
    });

    testWidgets('foregrounding re-joins the room and restores suppression',
        (WidgetTester tester) async {
      await pumpChat(tester);
      WidgetsBinding.instance
          .handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      PushNotificationService.dismissForegroundBanner();
      final int joinsBefore = socket.eventNames
          .where((String e) => e == 'conversation:join')
          .length;

      WidgetsBinding.instance
          .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();

      expect(
        socket.eventNames.where((String e) => e == 'conversation:join').length,
        joinsBefore + 1,
      );
      PushNotificationService.showForegroundMessage(
        _tapMessage(conversationId: 'c1'),
      );
      await tester.pump();
      expect(find.byType(ForegroundPushBanner), findsNothing);
    });

    testWidgets(
        'suppression holds while the socket is reconnecting (fix round 2, item 2)',
        (WidgetTester tester) async {
      await pumpChat(tester);
      // Earlier tests in this file leave the binding paused; make sure
      // this one starts from a resumed foreground state.
      WidgetsBinding.instance
          .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(PushNotificationService.openConversationId, 'c1');

      // The socket drops and starts reconnecting while the chat stays
      // open on screen. The open-chat flag does not depend on the
      // socket state, so the foreground push for this conversation
      // must still be suppressed — the message will render live once
      // the socket recovers (or via the polling fallback).
      socket.simulateState(SocketConnectionState.disconnected);
      await tester.pump();
      socket.simulateState(SocketConnectionState.reconnecting);
      await tester.pump();

      expect(PushNotificationService.openConversationId, 'c1');
      PushNotificationService.showForegroundMessage(
        _tapMessage(conversationId: 'c1'),
      );
      await tester.pump();
      expect(find.byType(ForegroundPushBanner), findsNothing);

      // ...while a push for another conversation still shows.
      PushNotificationService.showForegroundMessage(
        _tapMessage(conversationId: 'c-other'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ForegroundPushBanner), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
    });
  });

  group('widget: a tap navigates to the chat screen', () {
    testWidgets('terminated tap opens the chat at the tapped message',
        (WidgetTester tester) async {
      final _FakeChatRepository repository = _FakeChatRepository()
        ..conversations = <Conversation>[_conversation('c1', 'Chat One')]
        ..messages = <Message>[_message('m1', 'c1', 'hello world')];
      final _FakeSocketService socket = _FakeSocketService();
      addTearDown(socket.disposeFake);
      final GoRouter router = GoRouter(
        initialLocation: '/',
        routes: <RouteBase>[
          GoRoute(
            path: '/',
            builder: (_, __) =>
                const Scaffold(body: Text('home')),
          ),
          GoRoute(
            path: '/chat/:conversationId',
            builder: (_, GoRouterState state) => ChatScreen(
              conversationId: state.pathParameters['conversationId']!,
              targetMessageId: state.uri.queryParameters['messageId'],
            ),
          ),
        ],
      );
      _wireTapRouting(router);
      PushNotificationService.handleTerminatedLaunchMessage(
        _tapMessage(conversationId: 'c1', messageId: 'm1'),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            socketServiceProvider.overrideWithValue(socket),
            chatRepositoryProvider.overrideWithValue(repository),
            authProvider.overrideWith(
              (Ref ref) => _authenticatedAuthNotifier(),
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates:
                AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
          ),
        ),
      );
      await _settle(tester);
      expect(find.text('home'), findsOneWidget);

      // Signed in and past the splash: the stashed tap drains now.
      expect(
        PushNotificationService.deliverPendingNotificationTapIfReady(
          isAuthenticated: true,
          currentLocation: '/',
        ),
        isTrue,
      );
      await _settle(tester);

      expect(find.text('Chat One'), findsOneWidget);
      expect(find.text('hello world'), findsOneWidget);
    });
  });

  group('widget: terminated tap through the real router + splash', () {
    testWidgets('cold start from a tap lands on the chat, not /login',
        (WidgetTester tester) async {
      final _FakeChatRepository repository = _FakeChatRepository()
        ..conversations = <Conversation>[_conversation('c1', 'Chat One')]
        ..messages = <Message>[_message('m1', 'c1', 'hello world')];
      final _FakeSocketService socket = _FakeSocketService();
      addTearDown(socket.disposeFake);
      late AuthNotifier authNotifier;
      _wireTapRouting(appRouter);
      app_main.wirePendingNotificationTapDrain();
      PushNotificationService.handleTerminatedLaunchMessage(
        _tapMessage(conversationId: 'c1', messageId: 'm1'),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            socketServiceProvider.overrideWithValue(socket),
            chatRepositoryProvider.overrideWithValue(repository),
            aiRepositoryProvider.overrideWithValue(_FakeAiRepository()),
            storiesFeedProvider.overrideWith(_EmptyStoriesFeed.new),
            myMediaProvider.overrideWith(
              (Ref ref) async => <MyMediaAsset>[],
            ),
            notificationPreferencesRepositoryProvider.overrideWithValue(
              _FakeNotificationPreferencesRepository(),
            ),
            authProvider.overrideWith((Ref ref) {
              // Signed OUT at first: the session restore settles after
              // the first frame, as in production. Signing in
              // synchronously during provider creation would flip
              // authState mid-build and trip GoRouter's refresh.
              authNotifier = _signedOutAuthNotifier();
              return authNotifier;
            }),
          ],
          child: MaterialApp.router(
            routerConfig: appRouter,
            localizationsDelegates:
                AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
          ),
        ),
      );
      // Splash shows first; the drain must NOT fire while it is up.
      await tester.pump();
      expect(find.text('hello world'), findsNothing);
      // The session restore settles: signed in, still on the splash.
      _signIn(authNotifier);
      await tester.pump();
      // Past the splash brand moment (SplashScreen.minDisplay, 2.5 s
      // since the fix round): splash goes to '/', the drain fires, and
      // the tap lands on the chat.
      await tester.pump(
        SplashScreen.minDisplay + const Duration(milliseconds: 100),
      );
      await _settle(tester);

      expect(find.text('Chat One'), findsOneWidget);
      expect(find.text('hello world'), findsOneWidget);
    });
  });
}
