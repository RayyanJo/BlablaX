// Private @AI Q&A persistence tests (fix round 2, item 4).
//
// The private @AI question + answer lived only in ChatScreen state
// (`_privateAiQa`) and vanished when the screen was left. They are now
// persisted device-locally (SharedPreferences JSON, per conversation)
// via PrivateAiQaStore, so re-entering the conversation shows the
// previous Q&A. The server persists nothing, by design.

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
import 'package:blablax/features/chat/data/private_ai_qa_store.dart';
import 'package:blablax/features/chat/data/repositories/chat_repository.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/chat/presentation/providers/realtime_chat.dart';
import 'package:blablax/features/chat/presentation/screens/chat_screen.dart';
import 'package:blablax/features/settings/data/sound_service.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

Message _qaMessage(
  String id,
  String text, {
  String senderId = 'u1',
  bool isAiReply = false,
  List<MessageCitation> citations = const <MessageCitation>[],
}) =>
    Message(
      id: id,
      conversationId: 'g1',
      senderId: senderId,
      type: MessageType.text,
      text: text,
      createdAt: DateTime(2026, 12, 9, 18, 0),
      status: MessageStatus.sent,
      isAiReply: isAiReply,
      citations: citations,
      localOnly: true,
    );

void main() {
  const PrivateAiQaStore store = PrivateAiQaStore();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('PrivateAiQaStore', () {
    test('round-trips a question + answer with citations', () async {
      final List<Message> saved = <Message>[
        _qaMessage('local-qa-q-1', 'What is the capital of Jordan?'),
        _qaMessage(
          'local-qa-a-1',
          'Amman.',
          senderId: 'ai@blablax.local',
          isAiReply: true,
          citations: const <MessageCitation>[
            MessageCitation(messageId: 'm-9', content: 'We live in Amman'),
          ],
        ),
      ];
      await store.save('g1', saved);

      final List<Message> loaded = await store.load('g1');
      expect(loaded.length, 2);
      expect(loaded[0].text, 'What is the capital of Jordan?');
      expect(loaded[1].text, 'Amman.');
      expect(loaded[1].isAiReply, isTrue);
      expect(loaded[1].citations.single.messageId, 'm-9');
      // localOnly is deliberately NOT serialised by Message.toJson —
      // the store re-applies it on load.
      expect(loaded[0].localOnly, isTrue);
      expect(loaded[1].localOnly, isTrue);
    });

    test('load returns empty when nothing was saved', () async {
      expect(await store.load('g1'), isEmpty);
    });

    test('keeps only the last 50 Q&A pairs', () async {
      final List<Message> many = <Message>[
        for (int i = 0; i < 55; i++) ...<Message>[
          _qaMessage('q-$i', 'question $i'),
          _qaMessage('a-$i', 'answer $i', senderId: 'ai@blablax.local'),
        ],
      ];
      await store.save('g1', many);

      final List<Message> loaded = await store.load('g1');
      expect(loaded.length, PrivateAiQaStore.maxMessages);
      // The oldest 5 pairs were dropped; the newest pair survived.
      expect(loaded.first.text, 'question 5');
      expect(loaded.last.text, 'answer 54');
    });

    test('saving an empty list removes the key', () async {
      await store.save('g1', <Message>[_qaMessage('q-1', 'hi')]);
      expect(await store.load('g1'), isNotEmpty);
      await store.save('g1', <Message>[]);
      expect(await store.load('g1'), isEmpty);
    });

    test('clear removes the saved Q&A', () async {
      await store.save('g1', <Message>[_qaMessage('q-1', 'hi')]);
      await store.clear('g1');
      expect(await store.load('g1'), isEmpty);
    });

    test('conversations are isolated', () async {
      await store.save('g1', <Message>[_qaMessage('q-1', 'for g1')]);
      await store.save('g2', <Message>[_qaMessage('q-2', 'for g2')]);
      expect(
        (await store.load('g1')).single.text,
        'for g1',
      );
      expect(
        (await store.load('g2')).single.text,
        'for g2',
      );
    });

    test('corrupt stored JSON loads as empty, never throws', () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        PrivateAiQaStore.keyForConversation('g1'),
        '{not json',
      );
      expect(await store.load('g1'), isEmpty);
    });
  });

  group('ChatScreen reloads saved private Q&A on re-open (item 4)', () {
    late _StubSocketService socket;
    late _StubChatRepository repository;

    Future<void> pumpChat(WidgetTester tester) async {
      socket = _StubSocketService();
      addTearDown(socket.disposeFake);
      repository = _StubChatRepository()
        ..conversations = <Conversation>[
          Conversation(
            id: 'g1',
            title: 'Test Group',
            isGroup: true,
            updatedAt: DateTime(2026, 12, 3, 10, 0),
            participantIds: const <String>['u1', 'u2'],
          ),
        ]
        ..messages = <Message>[
          Message(
            id: 'm1',
            conversationId: 'g1',
            senderId: 'u2',
            type: MessageType.text,
            text: 'hello in the group',
            createdAt: DateTime(2026, 12, 3, 10, 0),
          ),
        ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            socketServiceProvider.overrideWithValue(socket),
            chatRepositoryProvider.overrideWithValue(repository),
            soundServiceProvider.overrideWithValue(
              AppSoundService(
                player: _NoopSoundPlayer(),
                isEnabled: () => true,
              ),
            ),
            authProvider.overrideWith(
              (Ref ref) => _authenticatedAuthNotifier(),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates:
                AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: ChatScreen(conversationId: 'g1'),
          ),
        ),
      );
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('saved Q&A shows when re-entering the conversation',
        (WidgetTester tester) async {
      // A previous visit asked privately and the Q&A was persisted.
      await store.save('g1', <Message>[
        _qaMessage('local-qa-q-1', 'What is the capital of Jordan?'),
        _qaMessage(
          'local-qa-a-1',
          'Amman.',
          senderId: 'ai@blablax.local',
          isAiReply: true,
        ),
      ]);

      await pumpChat(tester);
      expect(find.text('What is the capital of Jordan?'), findsOneWidget);
      expect(find.text('Amman.'), findsOneWidget);
      expect(find.text('hello in the group'), findsOneWidget);

      // Leaving and re-entering (a fresh screen instance) still shows
      // the same saved Q&A — it survives the rebuild.
      await pumpChat(tester);
      expect(find.text('What is the capital of Jordan?'), findsOneWidget);
      expect(find.text('Amman.'), findsOneWidget);
    });
  });
}

// ---- Minimal fakes for the widget test ----

class _StubSocketService extends SocketService {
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

class _NoopSoundPlayer implements SoundPlayer {
  @override
  Future<void> play(String asset) async {}
}

class _StubChatRepository implements ChatRepository {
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
      const StarredPage(items: <StarredMessage>[], total: 0);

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

class _StubAuthRepository implements AuthRepository {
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

AuthNotifier _authenticatedAuthNotifier() {
  final AuthNotifier notifier =
      AuthNotifier(_StubAuthRepository(), SecureStorageService());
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
