import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/network/socket_service.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/auth/data/models/auth_models.dart';
import 'package:blablax/features/auth/data/repositories/auth_repository.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/auth/presentation/screens/splash_screen.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/data/models/starred_message.dart';
import 'package:blablax/features/chat/data/repositories/chat_repository.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/chat/presentation/providers/realtime_chat.dart';
import 'package:blablax/features/chat/presentation/screens/chat_screen.dart';
import 'package:blablax/features/chat/presentation/screens/starred_messages_screen.dart';
import 'package:blablax/features/chat/presentation/widgets/dolphin_widgets.dart';
import 'package:blablax/features/chat/presentation/widgets/message_bubble.dart';
import 'package:blablax/features/chat/presentation/widgets/tailed_bubble.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// Widget tests for the branding/design round (items 24, 42, 44) and
/// the starred live-update fix (46) and bigger composer (47):
/// splash shows logo + slogan then transitions; the dolphin button
/// appears when the composer is empty and sends a real dolphin
/// message; a received dolphin renders the bundled logo asset;
/// tailed bubbles use the new styles; the composer is roomier;
/// unstarring from the hub removes the row at once.

class _FakeSocketService extends SocketService {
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
  void emit(String event, [dynamic data]) {}

  @override
  void on(String event, void Function(dynamic data) handler) {}

  void disposeFake() {
    unawaited(_states.close());
  }
}

class _FakeChatRepository implements ChatRepository {
  List<Message> messages = <Message>[];
  List<StarredMessage> starred = <StarredMessage>[];
  final List<MessageType> sentTypes = <MessageType>[];

  @override
  Future<List<Conversation>> getConversations() async =>
      const <Conversation>[];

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
  }) async {
    sentTypes.add(type);
    final Message sent = Message(
      id: 'm-sent-${sentTypes.length}',
      conversationId: conversationId,
      senderId: 'u1',
      type: type,
      text: text,
      createdAt: DateTime(2026, 12, 3, 10, 0),
      status: MessageStatus.sent,
    );
    messages = <Message>[...messages, sent];
    return sent;
  }

  @override
  Future<bool> toggleStar({
    required String conversationId,
    required String messageId,
  }) async {
    // Unstar on the "server": the starred row must not come back on
    // the hub's silent reload after the optimistic removal.
    starred.removeWhere((StarredMessage s) => s.id == messageId);
    return false;
  }

  @override
  Future<StarredPage> listStarred({
    int limit = 50,
    int offset = 0,
    String? query,
  }) async =>
      StarredPage(items: List<StarredMessage>.of(starred), total: starred.length);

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
  Future<UserModel> getCurrentUser() => throw UnimplementedError();
}

Message _text(String id, String text, {String senderId = 'u2'}) {
  return Message(
    id: id,
    conversationId: 'c1',
    senderId: senderId,
    type: MessageType.text,
    text: text,
    createdAt: DateTime(2026, 12, 3, 10, 0),
  );
}

Message _dolphin(String id, {String senderId = 'u2'}) {
  return Message(
    id: id,
    conversationId: 'c1',
    senderId: senderId,
    type: MessageType.dolphin,
    createdAt: DateTime(2026, 12, 3, 10, 0),
  );
}

/// Bounded pumps instead of pumpAndSettle: the typing indicator's
/// animation repeats forever, so pumpAndSettle would never settle.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pumpChatScreen(
  WidgetTester tester,
  _FakeChatRepository repository,
  _FakeSocketService socket,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        socketServiceProvider.overrideWithValue(socket),
        chatRepositoryProvider.overrideWithValue(repository),
        authProvider.overrideWith(
          (Ref ref) => AuthNotifier(
            _FakeAuthRepository(),
            SecureStorageService(),
          ),
        ),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: ChatScreen(conversationId: 'c1'),
      ),
    ),
  );
  await _settle(tester);
}

Finder _dolphinLogoImage() => find.byWidgetPredicate(
      (Widget widget) =>
          widget is Image &&
          widget.image is AssetImage &&
          (widget.image as AssetImage).assetName ==
              'assets/images/blablax-logo-dolphin.png',
    );

void main() {
  group('splash screen (item 24)', () {
    testWidgets('shows logo + slogan, then transitions into the app',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final GoRouter router = GoRouter(
        initialLocation: '/splash',
        routes: <RouteBase>[
          GoRoute(
            path: '/splash',
            builder: (BuildContext context, GoRouterState state) =>
                const SplashScreen(),
          ),
          GoRoute(
            path: '/',
            builder: (BuildContext context, GoRouterState state) =>
                const Scaffold(body: Text('home')),
          ),
          GoRoute(
            path: '/login',
            builder: (BuildContext context, GoRouterState state) =>
                const Scaffold(body: Text('login')),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            authProvider.overrideWith(
              (Ref ref) => AuthNotifier(
                _FakeAuthRepository(),
                SecureStorageService(),
              ),
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
          ),
        ),
      );
      await tester.pump();

      // The brand moment: dolphin logo + slogan on dark violet-black.
      expect(find.byKey(const Key('splash-logo')), findsOneWidget);
      expect(find.byKey(const Key('splash-slogan')), findsOneWidget);
      expect(find.text('Talk beyond words.'), findsOneWidget);
      expect(find.text('home'), findsNothing);

      // Past the minimum display (1.4 s) and the hard cap (5 s) the
      // splash must be gone — no artificial long wait.
      for (int i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.text('home'), findsOneWidget);
      expect(find.byKey(const Key('splash-logo')), findsNothing);
    });
  });

  group('dolphin quick-reaction (item 42)', () {
    late _FakeChatRepository repository;
    late _FakeSocketService socket;

    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      repository = _FakeChatRepository();
      socket = _FakeSocketService();
    });

    tearDown(() {
      socket.disposeFake();
    });

    testWidgets('dolphin button replaces Send while the composer is empty',
        (WidgetTester tester) async {
      await _pumpChatScreen(tester, repository, socket);

      expect(find.byTooltip('Send a dolphin'), findsOneWidget);
      expect(find.byIcon(Icons.send_rounded), findsNothing);

      // Typing swaps the dolphin for Send; clearing brings it back.
      await tester.enterText(find.byType(TextField), 'hi');
      await tester.pump();
      expect(find.byTooltip('Send a dolphin'), findsNothing);
      expect(find.byIcon(Icons.send_rounded), findsOneWidget);

      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      expect(find.byTooltip('Send a dolphin'), findsOneWidget);
    });

    testWidgets('tapping the dolphin sends a real dolphin message',
        (WidgetTester tester) async {
      await _pumpChatScreen(tester, repository, socket);

      await tester.tap(find.byTooltip('Send a dolphin'));
      await _settle(tester);

      expect(repository.sentTypes, contains(MessageType.dolphin));
      expect(find.byType(LeapingDolphin), findsOneWidget);
      expect(_dolphinLogoImage(), findsWidgets);
    });

    testWidgets('a received dolphin renders the bundled logo asset',
        (WidgetTester tester) async {
      repository.messages = <Message>[_dolphin('m1')];
      await _pumpChatScreen(tester, repository, socket);

      expect(find.byType(LeapingDolphin), findsOneWidget);
      expect(_dolphinLogoImage(), findsWidgets);
      // No bubble chrome and no text around a dolphin message.
      expect(find.byType(TailedBubble), findsNothing);
    });
  });

  group('tailed bubbles (item 44)', () {
    Future<void> pumpBubble(
      WidgetTester tester,
      Message message,
      bool isMine,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.dark),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: MessageBubble(message: message, isMine: isMine),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('own bubble uses the violet-indigo gradient',
        (WidgetTester tester) async {
      await pumpBubble(tester, _text('m1', 'hello'), true);

      final TailedBubble bubble =
          tester.widget<TailedBubble>(find.byType(TailedBubble));
      expect(bubble.gradient, BlablaXColors.chatOutgoingGradient);
      expect(bubble.color, isNull);
      expect(find.text('hello'), findsOneWidget);
    });

    testWidgets('incoming bubble uses the dark gray fill',
        (WidgetTester tester) async {
      await pumpBubble(tester, _text('m1', 'hello'), false);

      final TailedBubble bubble =
          tester.widget<TailedBubble>(find.byType(TailedBubble));
      expect(bubble.gradient, isNull);
      expect(bubble.color, BlablaXColors.incomingBubbleDark);
      expect(find.text('hello'), findsOneWidget);
    });
  });

  group('composer (item 47)', () {
    testWidgets('composer is roomier: two lines by default, up to ten',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final _FakeChatRepository repository = _FakeChatRepository();
      final _FakeSocketService socket = _FakeSocketService();
      addTearDown(socket.disposeFake);
      await _pumpChatScreen(tester, repository, socket);

      final TextField field =
          tester.widget<TextField>(find.byType(TextField));
      expect(field.minLines, 2);
      expect(field.maxLines, 10);
    });
  });

  group('starred hub live-update (item 46)', () {
    testWidgets('unstarring from the hub removes the row at once',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final _FakeChatRepository repository = _FakeChatRepository()
        ..starred = <StarredMessage>[
          StarredMessage(
            id: 'm1',
            conversationId: 'c1',
            conversationTitle: 'Demo Chat',
            senderId: 'u2',
            senderDisplayName: 'Demo',
            type: MessageType.text,
            content: 'hello starred world',
            createdAt: DateTime(2026, 12, 3, 10, 0),
            starredAt: DateTime(2026, 12, 3, 11, 0),
          ),
        ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            chatRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: StarredMessagesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('hello starred world'), findsOneWidget);

      // Unstar from the hub: no manual refresh — the row must go now.
      await tester.tap(find.byTooltip('Unstar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('hello starred world'), findsNothing);

      // And it stays gone after the hub's silent reload.
      await tester.pumpAndSettle();
      expect(find.text('hello starred world'), findsNothing);
    });
  });
}
