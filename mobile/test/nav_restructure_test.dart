import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/network/socket_service.dart';
import 'package:blablax/core/router/app_router.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/features/ai/data/models/ai_models.dart';
import 'package:blablax/features/ai/data/repositories/ai_repository.dart';
import 'package:blablax/features/ai/presentation/providers/ai_provider.dart';
import 'package:blablax/features/auth/data/models/auth_models.dart';
import 'package:blablax/features/auth/data/models/active_session.dart';
import 'package:blablax/features/auth/data/repositories/auth_repository.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/data/models/starred_message.dart';
import 'package:blablax/features/chat/data/repositories/chat_repository.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/chat/presentation/providers/realtime_chat.dart';
import 'package:blablax/features/chat/presentation/screens/archived_conversations_screen.dart';
import 'package:blablax/features/chat/presentation/screens/chat_screen.dart';
import 'package:blablax/features/chat/presentation/screens/starred_messages_screen.dart';
import 'package:blablax/features/media/data/my_media_repository.dart';
import 'package:blablax/features/media/data/stories_repository.dart';
import 'package:blablax/features/media/presentation/providers/media_providers.dart';
import 'package:blablax/features/settings/data/notification_preferences.dart';
import 'package:blablax/features/my_blablax/presentation/screens/my_blablax_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// Stories feed stub (batch B): the real feed hits the network, which
/// stalls inside widget tests here (the same async-IO quirk as file
/// writes) and leaves the tray's loading spinner animating forever,
/// so pumpAndSettle would never settle. The tray renders its honest
/// empty state from this stub.
/// Notification preferences that always report "everything on"
/// (round 1): the Settings tab loads them in initState, and the real
/// Dio call would leave the home shell spinning in tests.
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

/// Serves canned data; every untested call throws.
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
  List<Conversation> archived = <Conversation>[];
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
      List<Conversation>.of(archived);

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

class _FakeAiRepository implements AiRepository {
  _FakeAiRepository({this.usageTokens = 0});

  final int usageTokens;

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
  Future<AiUsage> getUsage() async => AiUsage(
        tokensUsed: usageTokens,
        quota: 1000,
        costEstimate: 0,
      );

  @override
  Future<GeneratedImage> generateImage({
    required String prompt,
    required AiImageSize size,
  }) =>
      throw UnimplementedError();
}

Conversation _conversation(String id, String title, {bool isGroup = false}) =>
    Conversation(
      id: id,
      title: title,
      isGroup: isGroup,
      updatedAt: DateTime(2026, 12, 3, 10, 0),
      participantIds: const <String>['u1', 'u2'],
    );

/// Bounded pumps instead of pumpAndSettle: animations repeat forever, so
/// pumpAndSettle never settles on screens with a typing indicator.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

List<Override> _overrides(
  _FakeChatRepository chatRepo,
  _FakeAiRepository aiRepo,
) =>
    <Override>[
      chatRepositoryProvider.overrideWithValue(chatRepo),
      aiRepositoryProvider.overrideWithValue(aiRepo),
      storiesFeedProvider.overrideWith(_EmptyStoriesFeed.new),
      // My media (round 1, GET /media) and notification preferences
      // (round 1, GET /notifications/preferences) are real network
      // calls in the app: stub them so pumpAndSettle can settle.
      myMediaProvider.overrideWith(
        (Ref ref) async => <MyMediaAsset>[],
      ),
      notificationPreferencesRepositoryProvider.overrideWithValue(
        _FakeNotificationPreferencesRepository(),
      ),
      authProvider.overrideWith(
        (Ref ref) => AuthNotifier(
          _FakeAuthRepository(),
          SecureStorageService(),
        ),
      ),
    ];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('6-tab home shell', () {
    Future<void> pumpHome(
      WidgetTester tester,
      _FakeChatRepository chatRepo,
      _FakeAiRepository aiRepo,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(chatRepo, aiRepo),
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows all six tabs in the approved order',
        (WidgetTester tester) async {
      final _FakeChatRepository chatRepo = _FakeChatRepository()
        ..conversations = <Conversation>[
          _conversation('c1', 'Chat One'),
          _conversation('g1', 'Group One', isGroup: true),
        ];
      await pumpHome(tester, chatRepo, _FakeAiRepository());
      for (final String label in <String>[
        'Chats',
        'Groups',
        'BlabaX AI',
        'MyBlablaX',
        'Profile',
        'Settings',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('Chats tab lists DMs only; Groups tab lists groups only',
        (WidgetTester tester) async {
      final _FakeChatRepository chatRepo = _FakeChatRepository()
        ..conversations = <Conversation>[
          _conversation('c1', 'Chat One'),
          _conversation('g1', 'Group One', isGroup: true),
        ];
      await pumpHome(tester, chatRepo, _FakeAiRepository());

      expect(find.text('Chat One'), findsOneWidget);
      expect(find.text('Group One'), findsNothing);

      await tester.tap(find.text('Groups'));
      await tester.pumpAndSettle();
      expect(find.text('Group One'), findsOneWidget);
      expect(find.text('Chat One'), findsNothing);
    });

    testWidgets('BlabaX hub lists the real AI chat and coming-soon rows',
        (WidgetTester tester) async {
      await pumpHome(
        tester,
        _FakeChatRepository(),
        _FakeAiRepository(),
      );
      await tester.tap(find.text('BlabaX AI'));
      await tester.pumpAndSettle();

      expect(find.text('AI Chat'), findsOneWidget);
      expect(find.text('Agents group'), findsOneWidget);
      // Agent Council is a REAL row now (round 1): it opens the
      // council rooms list, so it carries no "Coming soon" chip and
      // tapping it navigates (not asserted here — this pump has no
      // GoRouter, and navigation is covered by the council route
      // test in round1_fixes_test.dart).
      expect(find.text('Agent Council'), findsOneWidget);
      expect(find.text('Coming soon'), findsWidgets);

      // Tapping a coming-soon row is honest, not a dead button.
      // The memory section added above pushes 'Group catch-up'
      // below the fold in the test viewport, and the hub ListView
      // only builds visible rows — scroll it into view first.
      await tester.scrollUntilVisible(
        find.text('Group catch-up'),
        100,
      );
      await tester.tap(find.text('Group catch-up'));
      await tester.pump();
      expect(
        find.text('This feature is coming in a later step.'),
        findsOneWidget,
      );
    });

    testWidgets('Groups tab shows polls/communities/migration as coming soon',
        (WidgetTester tester) async {
      await pumpHome(
        tester,
        _FakeChatRepository(),
        _FakeAiRepository(),
      );
      await tester.tap(find.text('Groups'));
      await tester.pumpAndSettle();

      expect(find.text('Polls'), findsOneWidget);
      expect(find.text('Communities'), findsOneWidget);
      expect(find.text('Group migration kit'), findsOneWidget);

      await tester.tap(find.text('Polls'));
      await tester.pump();
      expect(
        find.text('This feature is coming in a later step.'),
        findsOneWidget,
      );
    });

    testWidgets('MyBlablaX shows starred, archive, stories, my media',
        (WidgetTester tester) async {
      await pumpHome(
        tester,
        _FakeChatRepository(),
        _FakeAiRepository(),
      );
      await tester.tap(find.text('MyBlablaX'));
      await tester.pumpAndSettle();

      expect(find.text('Starred messages'), findsWidgets);
      expect(find.text('Archived'), findsOneWidget);
      expect(find.text('Create status'), findsOneWidget);
      expect(find.textContaining('No media yet'), findsOneWidget);
      // No usage numbers invented: zero usage means no usage card.
      expect(find.text('AI usage'), findsNothing);

      // Batch B: creating a story opens the attach sheet (gallery /
      // camera), not the old coming-soon message.
      await tester.tap(find.text('Create status'));
      await tester.pumpAndSettle();
      expect(find.text('Photo from gallery'), findsOneWidget);
      expect(find.text('Take a photo'), findsOneWidget);
    });

    testWidgets('MyBlablaX shows the real AI usage card when usage exists',
        (WidgetTester tester) async {
      await pumpHome(
        tester,
        _FakeChatRepository(),
        _FakeAiRepository(usageTokens: 42),
      );
      await tester.tap(find.text('MyBlablaX'));
      await tester.pumpAndSettle();

      expect(find.text('AI usage'), findsOneWidget);
      expect(find.text('42 / 1000 tokens'), findsOneWidget);
    });

    testWidgets('Settings profile card switches to the Profile tab',
        (WidgetTester tester) async {
      await pumpHome(
        tester,
        _FakeChatRepository(),
        _FakeAiRepository(),
      );
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      // The profile card (no signed-in user in this test) shows the
      // fallback detail line; tapping it must open the Profile tab,
      // not push a separate route.
      expect(
        find.text('Sign-in details are not available yet.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Sign-in details are not available yet.'));
      await tester.pumpAndSettle();
      // Profile tab content: the save button of the profile form.
      expect(find.text('Save'), findsOneWidget);
    });
  });

  group('starred + archive from MyBlablaX', () {
    Future<void> pumpHub(WidgetTester tester, GoRouter router) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(
            _FakeChatRepository(),
            _FakeAiRepository(),
          ),
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates:
                AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Starred row opens the starred hub',
        (WidgetTester tester) async {
      final GoRouter router = GoRouter(
        initialLocation: '/',
        routes: <RouteBase>[
          GoRoute(
            path: '/',
            builder: (_, __) => const MyBlablaXScreen(),
          ),
          GoRoute(
            path: '/starred',
            builder: (_, __) => const StarredMessagesScreen(),
          ),
          GoRoute(
            path: '/archived',
            builder: (_, __) => const ArchivedConversationsScreen(),
          ),
        ],
      );
      await pumpHub(tester, router);

      await tester.tap(find.text('Starred messages').last);
      await tester.pumpAndSettle();
      expect(find.text('No starred messages yet'), findsOneWidget);
    });

    testWidgets('Archived row opens the archived screen',
        (WidgetTester tester) async {
      final GoRouter router = GoRouter(
        initialLocation: '/',
        routes: <RouteBase>[
          GoRoute(
            path: '/',
            builder: (_, __) => const MyBlablaXScreen(),
          ),
          GoRoute(
            path: '/starred',
            builder: (_, __) => const StarredMessagesScreen(),
          ),
          GoRoute(
            path: '/archived',
            builder: (_, __) => const ArchivedConversationsScreen(),
          ),
        ],
      );
      await pumpHub(tester, router);

      await tester.tap(find.text('Archived'));
      await tester.pumpAndSettle();
      expect(find.text('No archived chats'), findsOneWidget);
    });
  });

  group('bottom nav inside a chat', () {
    testWidgets('chat screen keeps the 6-tab nav visible',
        (WidgetTester tester) async {
      final _FakeChatRepository repository = _FakeChatRepository()
        ..conversations = <Conversation>[_conversation('c1', 'Chat One')]
        ..messages = <Message>[
          Message(
            id: 'm1',
            conversationId: 'c1',
            senderId: 'u2',
            type: MessageType.text,
            text: 'hello world',
            createdAt: DateTime(2026, 12, 3, 10, 0),
          ),
        ];
      final _FakeSocketService socket = _FakeSocketService();
      addTearDown(socket.disposeFake);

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

      expect(find.text('hello world'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      for (final String label in <String>[
        'Chats',
        'Groups',
        'BlabaX AI',
        'MyBlablaX',
        'Profile',
        'Settings',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
    });

    testWidgets(
        'tapping a tab in a chat lands DIRECTLY on that tab, not on '
        'the previous screen first (fix round 2026-12-09, item 12)',
        (WidgetTester tester) async {
      final _FakeChatRepository repository = _FakeChatRepository()
        ..conversations = <Conversation>[_conversation('c1', 'Chat One')]
        ..messages = <Message>[
          Message(
            id: 'm1',
            conversationId: 'c1',
            senderId: 'u2',
            type: MessageType.text,
            text: 'hello world',
            createdAt: DateTime(2026, 12, 3, 10, 0),
          ),
        ];
      final _FakeSocketService socket = _FakeSocketService();
      addTearDown(socket.disposeFake);
      // The real flow: the shell ('/') sits under the pushed chat
      // route, exactly as on the phone. Tapping a tab must switch
      // the shell to that tab — not pop back to the Chats list the
      // chat was opened from.
      final GoRouter router = GoRouter(
        initialLocation: '/',
        routes: <RouteBase>[
          GoRoute(
            path: '/',
            builder: (_, GoRouterState state) {
              final int tab = int.tryParse(
                      state.uri.queryParameters['tab'] ?? '') ??
                  0;
              return HomeScreen(initialTab: tab.clamp(0, 5));
            },
          ),
          GoRoute(
            path: '/chat/:conversationId',
            builder: (_, __) => const ChatScreen(conversationId: 'c1'),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            socketServiceProvider.overrideWithValue(socket),
            ..._overrides(repository, _FakeAiRepository()),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open the chat from the Chats list, like the user does.
      expect(find.text('Chat One'), findsOneWidget);
      await tester.tap(find.text('Chat One'));
      await _settle(tester);
      expect(find.text('hello world'), findsOneWidget);

      // Tap Settings in the chat's bottom nav.
      await tester.tap(find.text('Settings'));
      await _settle(tester);
      await tester.pump(const Duration(milliseconds: 500));

      // Direct landing on Settings: its profile card is showing…
      expect(
        find.text('Sign-in details are not available yet.'),
        findsOneWidget,
      );
      // …and the Chats list the chat was opened from is NOT the
      // visible screen (it must not flash through first).
      expect(find.text('Chat One'), findsNothing);
    });
  });
}
