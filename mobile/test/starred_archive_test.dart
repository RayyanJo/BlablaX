import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/network/socket_service.dart';
import 'package:blablax/core/storage/ai_starred_store.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/features/ai/data/models/ai_models.dart';
import 'package:blablax/features/ai/data/repositories/ai_repository.dart';
import 'package:blablax/features/ai/presentation/providers/ai_provider.dart';
import 'package:blablax/features/ai/presentation/screens/ai_chat_screen.dart';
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
import 'package:blablax/features/chat/presentation/screens/conversation_list_screen.dart';
import 'package:blablax/features/chat/presentation/screens/starred_messages_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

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
  final List<String?> starredQueries = <String?>[];
  final List<String> starToggles = <String>[];
  final List<(String, bool)> archiveCalls = <(String, bool)>[];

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
  }) async {
    starToggles.add(messageId);
    final int index = messages.indexWhere((Message m) => m.id == messageId);
    if (index < 0) return false;
    final bool next = !messages[index].starredByMe;
    messages[index] = messages[index].copyWith(starredByMe: next);
    return next;
  }

  @override
  Future<StarredPage> listStarred({
    int limit = 50,
    int offset = 0,
    String? query,
  }) async {
    starredQueries.add(query);
    final List<StarredMessage> filtered =
        (query == null || query.isEmpty)
            ? starred
            : starred
                .where(
                  (StarredMessage m) =>
                      (m.content ?? '')
                          .toLowerCase()
                          .contains(query.toLowerCase()),
                )
                .toList();
    return StarredPage(items: filtered, total: filtered.length);
  }

  @override
  Future<Conversation> setArchived({
    required String conversationId,
    required bool archived,
  }) async {
    archiveCalls.add((conversationId, archived));
    final List<Conversation> source =
        archived ? conversations : this.archived;
    final int index =
        source.indexWhere((Conversation c) => c.id == conversationId);
    Conversation updated;
    if (index >= 0) {
      updated = source[index].copyWith(archived: archived);
      source.removeAt(index);
    } else {
      updated = Conversation(
        id: conversationId,
        title: '',
        isGroup: false,
        updatedAt: DateTime.now(),
        participantIds: const <String>[],
        archived: archived,
      );
    }
    if (archived) {
      this.archived.add(updated);
    } else {
      conversations.add(updated);
    }
    return updated;
  }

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

/// Records socket emits instead of talking to a server.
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
  @override
  Future<List<AiModel>> listModels() async => const <AiModel>[
        AiModel(
          id: 'm1',
          provider: 'groq',
          displayName: 'Test Model',
          description: '',
          contextWindow: 0,
          supportsStreaming: true,
          supportsVision: false,
          isPremium: false,
        ),
      ];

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
      Stream<AiChatChunk>.value(const AiChatChunk(text: 'fresh reply'));

  @override
  Future<AiUsage> getUsage() => throw UnimplementedError();

  @override
  Future<GeneratedImage> generateImage({
    required String prompt,
    required AiImageSize size,
  }) =>
      throw UnimplementedError();
}

Conversation _conversation(String id, String title) => Conversation(
      id: id,
      title: title,
      isGroup: false,
      updatedAt: DateTime(2026, 12, 3, 10, 0),
      participantIds: const <String>['u1', 'u2'],
    );

Message _message(String id, String text, {bool starredByMe = false}) =>
    Message(
      id: id,
      conversationId: 'c1',
      senderId: 'u2',
      type: MessageType.text,
      text: text,
      createdAt: DateTime(2026, 12, 3, 10, 0),
      starredByMe: starredByMe,
    );

StarredMessage _starred(
  String id,
  String conversationId,
  String title,
  String content,
) =>
    StarredMessage(
      id: id,
      conversationId: conversationId,
      conversationTitle: title,
      senderId: 'u2',
      senderDisplayName: 'Demo',
      type: MessageType.text,
      content: content,
      createdAt: DateTime(2026, 12, 3, 10, 0),
      starredAt: DateTime(2026, 12, 3, 11, 0),
    );

/// Bounded pumps instead of pumpAndSettle: the chat screen's typing
/// indicator animation repeats forever, so pumpAndSettle never settles.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Message.starredByMe parsing', () {
    test('parses true when present, false when absent', () {
      final Message withStar = Message.fromJson(<String, dynamic>{
        'id': 'm1',
        'conversationId': 'c1',
        'senderId': 'u1',
        'type': 'text',
        'content': 'hi',
        'createdAt': '2026-12-03T10:00:00.000Z',
        'starredByMe': true,
      });
      expect(withStar.starredByMe, isTrue);
      final Message withoutStar = Message.fromJson(<String, dynamic>{
        'id': 'm2',
        'conversationId': 'c1',
        'senderId': 'u1',
        'type': 'text',
        'content': 'hi',
        'createdAt': '2026-12-03T10:00:00.000Z',
      });
      expect(withoutStar.starredByMe, isFalse);
    });

    test('StarredMessage parses the contract shape', () {
      final StarredMessage item = StarredMessage.fromJson(<String, dynamic>{
        'id': 'm1',
        'conversationId': 'c1',
        'conversationTitle': 'Demo',
        'senderId': 'u2',
        'senderDisplayName': 'Demo',
        'type': 'text',
        'content': 'hello starred',
        'createdAt': '2026-12-03T10:00:00.000Z',
        'starredAt': '2026-12-03T11:00:00.000Z',
      });
      expect(item.conversationTitle, 'Demo');
      expect(item.senderDisplayName, 'Demo');
      expect(item.content, 'hello starred');
      final StarredPage page =
          StarredPage.fromJson(<String, dynamic>{'items': <dynamic>[], 'total': 0});
      expect(page.total, 0);
      expect(page.items, isEmpty);
    });
  });

  group('AiStarredStore', () {
    test('toggle stars and unstars, and survives reload', () async {
      const AiStarredStore store = AiStarredStore();
      final AiStarredMessage item = AiStarredMessage(
        id: 'ai1',
        content: 'AI reply to keep',
        isUser: false,
        createdAt: DateTime(2026, 12, 3, 10, 0),
      );
      expect(await store.toggle(item), isTrue);
      expect(await store.isStarred('ai1'), isTrue);
      expect((await store.load()).length, 1);
      expect(await store.toggle(item), isFalse);
      expect(await store.isStarred('ai1'), isFalse);
      expect(await store.load(), isEmpty);
    });
  });

  group('star toggle in the chat long-press sheet', () {
    testWidgets('Star row stars the message and shows the gold marker',
        (WidgetTester tester) async {
      final _FakeChatRepository repository = _FakeChatRepository()
        ..messages = <Message>[_message('m1', 'hello world')];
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
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: Builder(
              builder: (BuildContext context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const ChatScreen(conversationId: 'c1'),
                        ),
                      );
                    },
                    child: const Text('Open chat'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('Open chat'));
      await _settle(tester);
      expect(find.text('hello world'), findsOneWidget);
      expect(find.byIcon(Icons.star), findsNothing);

      await tester.longPress(find.text('hello world'));
      await _settle(tester);
      expect(find.text('Star'), findsOneWidget);

      await tester.tap(find.text('Star'));
      await _settle(tester);

      expect(repository.starToggles, <String>['m1']);
      // The bubble now carries the small gold star marker.
      expect(find.byIcon(Icons.star), findsOneWidget);
    });

    testWidgets('Unstar row appears for an already-starred message',
        (WidgetTester tester) async {
      final _FakeChatRepository repository = _FakeChatRepository()
        ..messages = <Message>[
          _message('m1', 'hello world', starredByMe: true),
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
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: Builder(
              builder: (BuildContext context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const ChatScreen(conversationId: 'c1'),
                        ),
                      );
                    },
                    child: const Text('Open chat'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('Open chat'));
      await _settle(tester);

      expect(find.byIcon(Icons.star), findsOneWidget);
      await tester.longPress(find.text('hello world'));
      await _settle(tester);
      expect(find.text('Unstar'), findsOneWidget);
      expect(find.text('Star'), findsNothing);
    });
  });

  group('AI chat star', () {
    testWidgets('long-press menu offers Star and marks the bubble',
        (WidgetTester tester) async {
      final _FakeAiRepository repository = _FakeAiRepository();
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          aiRepositoryProvider.overrideWithValue(repository),
          aiChatProvider.overrideWith(
            (Ref ref) => AiChatNotifier(repository),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.read(aiChatProvider.notifier).state = <AiChatMessage>[
        AiChatMessage(
          id: 'a1',
          role: AiMessageRole.assistant,
          content: 'AI answer here',
          createdAt: DateTime(2026, 12, 3, 10, 0),
        ),
      ];
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: AiChatScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.longPress(find.text('AI answer here'));
      await tester.pumpAndSettle();
      expect(find.text('Star'), findsOneWidget);

      await tester.tap(find.text('Star'));
      await tester.pumpAndSettle();

      // The bubble now carries the gold star marker.
      expect(find.byIcon(Icons.star), findsOneWidget);
      // The star survived in the local store (the hub reads it).
      const AiStarredStore store = AiStarredStore();
      expect(await store.isStarred('a1'), isTrue);
    });
  });

  group('starred hub', () {
    Future<void> pumpHub(
      WidgetTester tester,
      _FakeChatRepository repository,
    ) async {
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
    }

    testWidgets('renders server items with search field',
        (WidgetTester tester) async {
      final _FakeChatRepository repository = _FakeChatRepository()
        ..starred = <StarredMessage>[
          _starred('m1', 'c1', 'Demo Chat', 'hello starred world'),
          _starred('m2', 'c2', 'Family', 'another starred note'),
        ];
      await pumpHub(tester, repository);

      expect(find.text('Starred messages'), findsOneWidget);
      expect(find.text('Search starred messages'), findsOneWidget);
      expect(find.text('hello starred world'), findsOneWidget);
      expect(find.text('another starred note'), findsOneWidget);
      expect(find.text('Demo Chat'), findsOneWidget);
      // Both items were sent by Demo.
      expect(find.text('Demo'), findsNWidgets(2));
    });

    testWidgets('search filters via the server q param',
        (WidgetTester tester) async {
      final _FakeChatRepository repository = _FakeChatRepository()
        ..starred = <StarredMessage>[
          _starred('m1', 'c1', 'Demo Chat', 'hello starred world'),
          _starred('m2', 'c2', 'Family', 'another starred note'),
        ];
      await pumpHub(tester, repository);

      await tester.enterText(
        find.byType(TextField),
        'another',
      );
      // Debounce (300 ms) + load.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(repository.starredQueries.last, 'another');
      expect(find.text('another starred note'), findsOneWidget);
      expect(find.text('hello starred world'), findsNothing);
    });

    testWidgets('merges locally starred AI messages, marked as AI chat',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'ai_starred:v1': jsonEncode(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'ai1',
            'content': 'AI starred reply',
            'isUser': false,
            'createdAt': '2026-12-03T12:00:00.000',
          },
        ]),
      });
      final _FakeChatRepository repository = _FakeChatRepository()
        ..starred = <StarredMessage>[
          _starred('m1', 'c1', 'Demo Chat', 'hello starred world'),
        ];
      await pumpHub(tester, repository);

      expect(find.text('AI starred reply'), findsOneWidget);
      expect(find.text('AI chat'), findsOneWidget);
      expect(find.text('hello starred world'), findsOneWidget);
    });

    testWidgets('empty state when nothing is starred',
        (WidgetTester tester) async {
      await pumpHub(tester, _FakeChatRepository());
      expect(find.text('No starred messages yet'), findsOneWidget);
    });
  });

  group('archive', () {
    Future<void> pumpList(
      WidgetTester tester,
      _FakeChatRepository repository,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            chatRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: ConversationListScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('long-press Archive removes the conversation from the list',
        (WidgetTester tester) async {
      final _FakeChatRepository repository = _FakeChatRepository()
        ..conversations = <Conversation>[
          _conversation('c1', 'Chat One'),
          _conversation('c2', 'Chat Two'),
        ];
      await pumpList(tester, repository);

      expect(find.text('Chat One'), findsOneWidget);
      expect(find.text('Chat Two'), findsOneWidget);
      // Shortcut rows are present on top of the list.
      expect(find.text('Starred messages'), findsOneWidget);
      expect(find.text('Archived'), findsOneWidget);

      await tester.longPress(find.text('Chat One'));
      await tester.pumpAndSettle();
      expect(find.text('Archive'), findsOneWidget);

      await tester.tap(find.text('Archive'));
      await tester.pumpAndSettle();

      expect(repository.archiveCalls, <(String, bool)>[('c1', true)]);
      expect(find.text('Chat One'), findsNothing);
      expect(find.text('Chat Two'), findsOneWidget);
    });

    testWidgets('archived screen renders and Unarchive removes the chat',
        (WidgetTester tester) async {
      final _FakeChatRepository repository = _FakeChatRepository()
        ..archived = <Conversation>[_conversation('c9', 'Archived One')];
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            chatRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: ArchivedConversationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Archived'), findsWidgets);
      expect(find.text('Archived One'), findsOneWidget);
      expect(find.byTooltip('Unarchive'), findsOneWidget);

      await tester.tap(find.byTooltip('Unarchive'));
      await tester.pumpAndSettle();

      expect(repository.archiveCalls, <(String, bool)>[('c9', false)]);
      expect(find.text('Archived One'), findsNothing);
      expect(find.text('No archived chats'), findsOneWidget);
    });
  });
}
