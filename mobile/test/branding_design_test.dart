import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/network/socket_service.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/core/theme/app_theme.dart';
import 'package:blablax/core/theme/brand_background.dart';
import 'package:blablax/core/theme/design_tokens.dart';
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
  List<StarredMessage> starred = <StarredMessage>[];
  final List<MessageType> sentTypes = <MessageType>[];

  @override
  Future<List<Conversation>> getConversations() async => const <Conversation>[];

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
      StarredPage(
          items: List<StarredMessage>.of(starred), total: starred.length);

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
  Future<UserPresence> getPresence(String userId) => throw UnimplementedError();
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
              'assets/images/blablax-logo-b-dolphin.png',
    );

/// Item 62 (no sticker): no large static dolphin image anywhere in the
/// message list. The only Image allowed inside a [MessageBubble] is the
/// history chip's tiny 18 px glyph — anything bigger is a sticker
/// sitting in the list.
void _expectNoStickerImage(WidgetTester tester) {
  final Finder inBubbles = find.descendant(
    of: find.byType(MessageBubble),
    matching: find.byType(Image),
  );
  for (final Image image in tester.widgetList<Image>(inBubbles)) {
    expect(image.width, isNotNull, reason: 'every image must size itself');
    expect(image.width!, lessThanOrEqualTo(24),
        reason: 'an image bigger than the chip glyph is a sticker');
  }
}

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

      // The brand moment: white B logo + slogan on the DEEP-BLUE
      // identity background (rebrand 2026-12-09, approved mockup v4).
      expect(find.byKey(const Key('splash-logo')), findsOneWidget);
      expect(find.byKey(const Key('splash-slogan')), findsOneWidget);
      expect(find.text('Talk beyond words.'), findsOneWidget);
      expect(find.byType(BrandBackground), findsOneWidget);
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        BlablaXColors.brandDeepTop,
      );
      expect(find.text('home'), findsNothing);

      // Past the minimum display (2.5 s) and the hard cap (5 s) the
      // splash must be gone — no artificial long wait.
      for (int i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.text('home'), findsOneWidget);
      expect(find.byKey(const Key('splash-logo')), findsNothing);
    });

    testWidgets(
        'ONE splash: the logo is static, only the waves animate '
        '(fix round 2026-12-09, item 2)', (WidgetTester tester) async {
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

      // The logo is fully visible on the very first frame — no
      // fade-in, no scale-up: it must never disappear and reappear
      // (that was the "splash shows twice" Ibrahim reported).
      expect(find.byKey(const Key('splash-logo')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SplashScreen),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      // …and the background is in animated-waves mode: the waves
      // drift while the logo stays put.
      final BrandBackground background =
          tester.widget<BrandBackground>(find.byType(BrandBackground));
      expect(background.animateWaves, isTrue);
      // The logo does not move between frames.
      final Offset first = tester.getTopLeft(find.byKey(const Key('splash-logo')));
      await tester.pump(const Duration(milliseconds: 800));
      expect(
        tester.getTopLeft(find.byKey(const Key('splash-logo'))),
        first,
      );
    });
  });

  group('dolphin button removed (fix round 2026-12-09, item 4)', () {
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

    testWidgets('Send is always shown; no dolphin button in the composer',
        (WidgetTester tester) async {
      await _pumpChatScreen(tester, repository, socket);

      // The composer shows Send even while empty — the dolphin
      // quick-reaction button is gone from the entire app.
      expect(find.byIcon(Icons.send_rounded), findsOneWidget);
      expect(find.byTooltip('Send a dolphin'), findsNothing);

      // Typing keeps Send (there is no dolphin to swap back to).
      await tester.enterText(find.byType(TextField), 'hi');
      await tester.pump();
      expect(find.byIcon(Icons.send_rounded), findsOneWidget);
      expect(find.byTooltip('Send a dolphin'), findsNothing);

      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      expect(find.byIcon(Icons.send_rounded), findsOneWidget);
    });

    testWidgets(
        'a received dolphin renders the minimal static chip, not a '
        'sticker, and never animates', (WidgetTester tester) async {
      repository.messages = <Message>[_dolphin('m1')];
      await _pumpChatScreen(tester, repository, socket);

      // Item 62: no big static dolphin image in the list — just the
      // small chip (whose tiny glyph is the bundled blue logo asset).
      expect(find.byType(DolphinMessageChip), findsOneWidget);
      _expectNoStickerImage(tester);
      expect(_dolphinLogoImage(), findsWidgets);
      // No bubble chrome around a dolphin message.
      expect(find.byType(TailedBubble), findsNothing);
      // The chip is static: tapping it plays nothing (the swim is
      // gone) and the chip stays exactly as it was.
      await tester.tap(find.byType(DolphinMessageChip));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(DolphinMessageChip), findsOneWidget);
      _expectNoStickerImage(tester);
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

    testWidgets('own bubble uses the blue gradient',
        (WidgetTester tester) async {
      await pumpBubble(tester, _text('m1', 'hello'), true);

      final TailedBubble bubble =
          tester.widget<TailedBubble>(find.byType(TailedBubble));
      expect(bubble.gradient, BlablaXColors.chatOutgoingGradient);
      expect(bubble.color, isNull);
      expect(find.text('hello'), findsOneWidget);
    });

    testWidgets('incoming bubble uses the dark slate-blue fill',
        (WidgetTester tester) async {
      await pumpBubble(tester, _text('m1', 'hello'), false);

      final TailedBubble bubble =
          tester.widget<TailedBubble>(find.byType(TailedBubble));
      expect(bubble.gradient, isNull);
      expect(bubble.color, BlablaXColors.incomingBubbleDark);
      expect(find.text('hello'), findsOneWidget);
    });
  });

  group('blue rebrand (2026-12-03 21:58, confirmed 22:00)', () {
    test('theme primary is the Muse-logo blue, not violet', () {
      expect(BlablaXColors.blue, const Color(0xFF2B7FFF));
      expect(BlablaXColors.primary, BlablaXColors.blue);
      expect(
        AppTheme.lightTheme.colorScheme.primary,
        const Color(0xFF2B7FFF),
      );
      // Dark mode primary is the lighter blue, readable on navy.
      expect(
        AppTheme.darkTheme.colorScheme.primary,
        const Color(0xFF60A5FA),
      );
    });

    test('blue gradient stops are the AA-safe filled-surface blues', () {
      expect(BlablaXColors.blueDeep, const Color(0xFF2563EB));
      expect(BlablaXColors.blueDark, const Color(0xFF1D63E8));
      expect(BlablaXColors.blueDeepest, const Color(0xFF1E40AF));
      expect(
        BlablaXColors.chatOutgoingGradient.colors,
        const <Color>[
          Color(0xFF2563EB),
          Color(0xFF1D63E8),
          Color(0xFF1E40AF),
        ],
      );
      expect(
        BlablaXColors.brandGradient.colors,
        const <Color>[
          Color(0xFF2B7FFF),
          Color(0xFF2563EB),
          Color(0xFF1D63E8),
        ],
      );
    });

    test('light base is clean white-blue, dark is blue-black', () {
      expect(BlablaXColors.backgroundLight, const Color(0xFFF8FAFF));
      expect(BlablaXColors.incomingBubbleLight, const Color(0xFFFFFFFF));
      expect(BlablaXColors.backgroundDark, const Color(0xFF0A1628));
      expect(BlablaXColors.chatBackgroundDark, const Color(0xFF0D1B30));
      expect(BlablaXColors.incomingBubbleDark, const Color(0xFF1C2E4A));
    });

    test('the in-app logo is the new B logo, blue and white', () {
      expect(
        kDolphinLogoAsset,
        'assets/images/blablax-logo-b-dolphin.png',
      );
      expect(
        kDolphinLogoWhiteAsset,
        'assets/images/blablax-logo-b-dolphin-white.png',
      );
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

      final TextField field = tester.widget<TextField>(find.byType(TextField));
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
