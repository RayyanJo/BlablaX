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
  Stream<String> sendChatMessage({
    required String modelId,
    required List<AiChatMessage> history,
    String? agentId,
  }) =>
      Stream<String>.value('fresh reply');

  @override
  Future<AiUsage> getUsage() => throw UnimplementedError();
}

AiChatMessage _message(String id, AiMessageRole role, String content) {
  return AiChatMessage(
    id: id,
    role: role,
    content: content,
    createdAt: DateTime(2026, 12, 3, 10, 0),
  );
}

ProviderContainer _containerWith(_FakeAiRepository repository) {
  return ProviderContainer(
    overrides: <Override>[
      aiRepositoryProvider.overrideWithValue(repository),
      aiChatProvider.overrideWith(
        (Ref ref) => AiChatNotifier(repository),
      ),
    ],
  );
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

/// Mocks the share_plus platform channel and records the shared text.
/// Returns '' (dismissed) so Share.share completes without a sheet.
void _mockShareSheet(
  WidgetTester tester,
  void Function(String? text) onShare,
) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('dev.fluttercommunity.plus/share'),
    (MethodCall methodCall) async {
      if (methodCall.method == 'share') {
        onShare((methodCall.arguments as Map)['text'] as String?);
        return '';
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/share'),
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

  testWidgets('Forward shares the reply text via the system share sheet',
      (WidgetTester tester) async {
    String? sharedText;
    _mockShareSheet(tester, (String? text) => sharedText = text);

    final _FakeAiRepository repository = _FakeAiRepository();
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);
    container.read(aiChatProvider.notifier).state = <AiChatMessage>[
      _message('a1', AiMessageRole.assistant, '**Hello** there'),
    ];
    await _pumpAiChatScreen(tester, container);

    await _longPressMessage(tester, 'Hello there');
    await tester.tap(find.text('إعادة توجيه'));
    await tester.pumpAndSettle();

    // Shared as shown (no markdown markers), not the raw text.
    expect(sharedText, 'Hello there');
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
