import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/storage/ai_chat_history_store.dart';
import 'package:blablax/features/ai/data/models/ai_models.dart';
import 'package:blablax/features/ai/data/repositories/ai_repository.dart';
import 'package:blablax/features/ai/presentation/providers/ai_provider.dart';
import 'package:blablax/features/ai/presentation/screens/ai_chat_screen.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/data/models/starred_message.dart';
import 'package:blablax/features/chat/data/repositories/chat_repository.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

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

AiChatMessage _message(String id, AiMessageRole role, String content) {
  return AiChatMessage(
    id: id,
    role: role,
    content: content,
    createdAt: DateTime(2026, 12, 3, 10, 0),
  );
}

ProviderContainer _containerWith(
  _FakeAiRepository repository, {
  _FakeChatRepository? chatRepository,
}) {
  return ProviderContainer(
    overrides: <Override>[
      aiRepositoryProvider.overrideWithValue(repository),
      aiChatProvider.overrideWith(
        (Ref ref) => AiChatNotifier(repository),
      ),
      if (chatRepository != null)
        chatRepositoryProvider.overrideWithValue(chatRepository),
      if (chatRepository != null)
        conversationsProvider.overrideWith(_FakeConversationsNotifier.new),
    ],
  );
}

/// Minimal chat repository: only sending matters here (the AI forward
/// path is a normal send into the picked conversation).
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

  final List<MessageType> sentTypes = <MessageType>[];
  final List<String> sentTexts = <String>[];
  final List<String> sentConversationIds = <String>[];

  @override
  Future<List<Conversation>> getConversations() async => const <Conversation>[];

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
      const <Message>[];

  @override
  Future<Message> sendMessage({
    required String conversationId,
    required MessageType type,
    String? text,
    String? mediaId,
    String? replyToId,
  }) async {
    sentTypes.add(type);
    sentConversationIds.add(conversationId);
    if (text != null) sentTexts.add(text);
    return Message(
      id: 'm-sent-${sentTypes.length}',
      conversationId: conversationId,
      senderId: 'u1',
      type: type,
      text: text,
      mediaUrl: mediaId,
      createdAt: DateTime(2026, 12, 3, 10, 0),
    );
  }

  @override
  Future<List<Message>> searchMessages(String query, {int limit = 20}) =>
      throw UnimplementedError();

  @override
  Future<void> markRead({
    required String conversationId,
    required String messageId,
  }) async {}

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
    int? seconds,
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
  Future<List<Conversation>> listArchived() async => const <Conversation>[];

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

class _FakeConversationsNotifier extends ConversationsNotifier {
  @override
  Future<List<Conversation>> build() async => <Conversation>[
        Conversation(
          id: 'c1',
          title: 'Sara',
          isGroup: false,
          updatedAt: DateTime(2026, 12, 3, 10, 0),
          participantIds: const <String>['u1', 'u2'],
        ),
        Conversation(
          id: 'c2',
          title: 'Work group',
          isGroup: true,
          updatedAt: DateTime(2026, 12, 3, 10, 0),
          participantIds: const <String>['u1', 'u2'],
        ),
      ];
}

Future<void> _pumpAiChatScreen(
  WidgetTester tester,
  ProviderContainer container,
) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('ar'),
        home: AiChatScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Long-presses the bubble showing [text] and waits for the action
/// sheet to open.
Future<void> _longPressMessage(WidgetTester tester, String text) async {
  await tester.longPress(find.text(text));
  await tester.pumpAndSettle();
}

/// The test binding has no platform handler for the clipboard channel,
/// so Clipboard.setData would hang forever: mock it and record what
/// was "copied".
void _mockClipboard(WidgetTester tester, void Function(String? text) onSet) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (MethodCall methodCall) async {
      switch (methodCall.method) {
        case 'Clipboard.setData':
          onSet((methodCall.arguments as Map)['text'] as String?);
          return null;
        case 'Clipboard.getData':
          return null;
        default:
          return null;
      }
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('long-press on an AI reply opens the action menu (no Edit)',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository();
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);
    container.read(aiChatProvider.notifier).state = <AiChatMessage>[
      _message('a1', AiMessageRole.assistant, 'AI answer here'),
    ];
    await _pumpAiChatScreen(tester, container);

    await _longPressMessage(tester, 'AI answer here');

    // Round 4, item 38: long-press is a menu now, not copy-only.
    expect(find.text('رد'), findsOneWidget);
    expect(find.text('إعادة توجيه'), findsOneWidget);
    expect(find.text('نسخ'), findsOneWidget);
    expect(find.text('حذف'), findsOneWidget);
    // Edit applies to the user's own messages only: it must not
    // appear on an assistant reply (no dead buttons).
    expect(find.text('تعديل'), findsNothing);
  });

  testWidgets('long-press on the user message offers all five actions',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository();
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);
    container.read(aiChatProvider.notifier).state = <AiChatMessage>[
      _message('u1', AiMessageRole.user, 'my question'),
    ];
    await _pumpAiChatScreen(tester, container);

    await _longPressMessage(tester, 'my question');

    expect(find.text('رد'), findsOneWidget);
    expect(find.text('إعادة توجيه'), findsOneWidget);
    expect(find.text('تعديل'), findsOneWidget);
    expect(find.text('نسخ'), findsOneWidget);
    expect(find.text('حذف'), findsOneWidget);
  });

  testWidgets('swipe left on an AI reply opens the same menu',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository();
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);
    container.read(aiChatProvider.notifier).state = <AiChatMessage>[
      _message('a1', AiMessageRole.assistant, 'AI answer here'),
    ];
    await _pumpAiChatScreen(tester, container);

    await tester.fling(
      find.text('AI answer here'),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();

    expect(find.text('رد'), findsOneWidget);
    expect(find.text('إعادة توجيه'), findsOneWidget);
    expect(find.text('نسخ'), findsOneWidget);
    expect(find.text('حذف'), findsOneWidget);
  });

  testWidgets('swipe right on an AI reply opens the same menu',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository();
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);
    container.read(aiChatProvider.notifier).state = <AiChatMessage>[
      _message('a1', AiMessageRole.assistant, 'AI answer here'),
    ];
    await _pumpAiChatScreen(tester, container);

    await tester.fling(
      find.text('AI answer here'),
      const Offset(300, 0),
      1000,
    );
    await tester.pumpAndSettle();

    expect(find.text('رد'), findsOneWidget);
    expect(find.text('نسخ'), findsOneWidget);
  });

  testWidgets('Reply quotes the message in the follow-up',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository();
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);
    container.read(aiChatProvider.notifier).state = <AiChatMessage>[
      _message('u1', AiMessageRole.user, 'my question'),
      _message('a1', AiMessageRole.assistant, 'AI answer here'),
    ];
    await _pumpAiChatScreen(tester, container);

    await _longPressMessage(tester, 'AI answer here');
    await tester.tap(find.text('رد'));
    await tester.pumpAndSettle();

    // A preview strip above the composer shows what is answered.
    expect(find.textContaining('رد'), findsWidgets);

    await tester.enterText(find.byType(TextField), 'and then?');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    expect(find.text('and then?'), findsOneWidget);
    // The follow-up carries the quote of the answered message.
    final AiChatMessage sent = container
        .read(aiChatProvider)
        .lastWhere((m) => m.role == AiMessageRole.user);
    expect(sent.replyToExcerpt, 'AI answer here');
    expect(sent.replyToId, 'a1');
  });

  testWidgets(
      'Forward forwards the reply text in-app via the picker '
      '(item 58)', (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository();
    final _FakeChatRepository chatRepository = _FakeChatRepository();
    final ProviderContainer container = _containerWith(
      repository,
      chatRepository: chatRepository,
    );
    addTearDown(container.dispose);
    container.read(aiChatProvider.notifier).state = <AiChatMessage>[
      _message('a1', AiMessageRole.assistant, '**Hello** there'),
    ];
    await _pumpAiChatScreen(tester, container);

    await _longPressMessage(tester, 'Hello there');
    await tester.tap(find.text('إعادة توجيه'));
    await tester.pumpAndSettle();

    // In-app forward (item 58): the conversation picker opens
    // instead of the old system share sheet. Pick a conversation.
    expect(find.text('إعادة توجيه إلى…'), findsOneWidget);
    expect(find.text('Sara'), findsOneWidget);
    await tester.tap(find.text('Sara'));
    await tester.pumpAndSettle();

    // Forwarded as shown (no markdown markers), not the raw text,
    // into the picked conversation.
    expect(chatRepository.sentTypes, <MessageType>[MessageType.text]);
    expect(chatRepository.sentTexts, <String>['Hello there']);
    expect(chatRepository.sentConversationIds, <String>['c1']);
  });

  testWidgets('Edit prefills the prompt and resends the edited version',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository();
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);
    container.read(aiChatProvider.notifier).state = <AiChatMessage>[
      _message('u1', AiMessageRole.user, 'original prompt'),
      _message('a1', AiMessageRole.assistant, 'original reply'),
    ];
    await _pumpAiChatScreen(tester, container);

    await _longPressMessage(tester, 'original prompt');
    await tester.tap(find.text('تعديل'));
    await tester.pumpAndSettle();

    // The prompt is prefilled in the composer for editing (it also
    // still shows in its bubble and in the edit preview strip, so
    // the text appears three times on screen — check the composer
    // field itself).
    final EditableText field =
        tester.widget<EditableText>(find.byType(EditableText));
    expect(field.controller.text, 'original prompt');
    expect(find.textContaining('تعديل'), findsWidgets);

    await tester.enterText(find.byType(TextField), 'edited prompt');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    // The old prompt and its reply are replaced by the new exchange.
    expect(find.text('edited prompt'), findsOneWidget);
    expect(find.text('original prompt'), findsNothing);
    expect(find.text('original reply'), findsNothing);
    expect(find.text('fresh reply'), findsOneWidget);
  });

  testWidgets('Copy from the menu copies the reply as shown (no markdown)',
      (WidgetTester tester) async {
    String? clipboardText;
    _mockClipboard(tester, (String? text) => clipboardText = text);

    final _FakeAiRepository repository = _FakeAiRepository();
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);
    container.read(aiChatProvider.notifier).state = <AiChatMessage>[
      _message('a1', AiMessageRole.assistant, '**Hello** there'),
    ];
    await _pumpAiChatScreen(tester, container);

    await _longPressMessage(tester, 'Hello there');
    await tester.tap(find.text('نسخ'));
    await tester.pumpAndSettle();

    expect(clipboardText, 'Hello there');
    expect(find.text('تم النسخ'), findsOneWidget);
  });

  testWidgets('Delete removes the message and it stays gone after restart',
      (WidgetTester tester) async {
    // Round 4, item 38b: a deleted message must not come back after
    // a restart — the delete has to reach the persisted history too.
    const AiChatHistoryStore store = AiChatHistoryStore();
    await store.save(<AiChatMessage>[
      _message('u1', AiMessageRole.user, 'keep me'),
      _message('a1', AiMessageRole.assistant, 'delete me'),
    ]);

    final _FakeAiRepository repository = _FakeAiRepository();
    final ProviderContainer first = _containerWith(repository);
    addTearDown(first.dispose);
    await _pumpAiChatScreen(tester, first);
    expect(find.text('delete me'), findsOneWidget);

    await _longPressMessage(tester, 'delete me');
    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();

    expect(find.text('delete me'), findsNothing);
    expect(find.text('تم الحذف'), findsOneWidget);
    expect(find.text('keep me'), findsOneWidget);

    // "Restart": a brand-new container over the same saved prefs.
    // The old screen is unmounted first so the new pump mounts a
    // fresh screen (and its initState restore) instead of reusing
    // the old screen's element.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    final ProviderContainer second = _containerWith(repository);
    addTearDown(second.dispose);
    await _pumpAiChatScreen(tester, second);
    expect(find.text('delete me'), findsNothing);
    expect(find.text('keep me'), findsOneWidget);
  });
}
