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
  Stream<AiChatChunk> sendChatMessage({
    required String modelId,
    required List<AiChatMessage> history,
    String? agentId,
}) =>
      const Stream<AiChatChunk>.empty();

  @override
  Future<AiUsage> getUsage() => throw UnimplementedError();

  @override
  Future<GeneratedImage> generateImage({
    required String prompt,
    required AiImageSize size,
  }) =>
      throw UnimplementedError();
}

/// A repository whose model list arrives late (fix round 2, item 2):
/// the history restore finishes first, while the screen still shows
/// the models loading spinner instead of the message list.
class _DelayedModelsRepository extends _FakeAiRepository {
  @override
  Future<List<AiModel>> listModels() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return super.listModels();
  }
}

AiChatMessage _message(String id, AiMessageRole role, String content) {
  return AiChatMessage(
    id: id,
    role: role,
    content: content,
    createdAt: DateTime(2026, 12, 3, 10, 0),
  );
}

/// Direction of the nearest [Directionality] ancestor of the [Text]
/// widget showing [text] — the per-message direction the bubble adds.
TextDirection _directionOf(WidgetTester tester, String text) {
  final Element element = tester.element(find.text(text));
  final Directionality? wrapper =
      element.findAncestorWidgetOfExactType<Directionality>();
  return wrapper!.textDirection;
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

/// Bounded pumps instead of pumpAndSettle for moments a transient
/// animation never settles: the "Copied" snackbar (2 s) would expire
/// under pumpAndSettle's fast-forward, and the streaming indicator's
/// indeterminate spinner never stops.
Future<void> _pumpFrames(WidgetTester tester) async {
  for (int i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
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

  testWidgets(
      'AI bubbles get their own direction and replies lose markdown symbols',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository();
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);
    container.read(aiChatProvider.notifier).state = <AiChatMessage>[
      _message('u1', AiMessageRole.user, 'How are you?'),
      _message('a1', AiMessageRole.assistant, '**Hello** there\n# Title'),
      _message('a2', AiMessageRole.assistant, 'مرحبا، كيف حالك؟'),
    ];

    await _pumpAiChatScreen(tester, container);

    // In an Arabic-locale app the ambient direction is RTL. The English
    // user question and the English AI reply must each read LTR —
    // without it, the trailing "?" of "How are you?" lands at the far
    // left end of the line, away from "you" (report 26a). The Arabic
    // reply stays RTL.
    expect(_directionOf(tester, 'How are you?'), TextDirection.ltr);
    expect(_directionOf(tester, 'Hello there\nTitle'), TextDirection.ltr);
    expect(
      _directionOf(tester, 'مرحبا، كيف حالك؟'),
      TextDirection.rtl,
    );

    // The AI reply renders without its Markdown markers (report 26b):
    // bold markers and the heading marker are gone.
    expect(find.text('Hello there\nTitle'), findsOneWidget);
    expect(find.textContaining('**'), findsNothing);
    expect(find.textContaining('#'), findsNothing);
    // The Arabic reply is untouched, and the user's own text is shown
    // exactly as typed.
    expect(find.text('مرحبا، كيف حالك؟'), findsOneWidget);
    expect(find.text('How are you?'), findsOneWidget);
  });

  testWidgets('copy button copies the reply as shown (no markdown)',
      (WidgetTester tester) async {
    String? clipboardText;
    _mockClipboard(tester, (String? text) => clipboardText = text);

    final _FakeAiRepository repository = _FakeAiRepository();
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);
    container.read(aiChatProvider.notifier).state = <AiChatMessage>[
      _message('a1', AiMessageRole.assistant, '**Hello** there\n# Title'),
    ];

    await _pumpAiChatScreen(tester, container);

    await tester.tap(find.byIcon(Icons.copy_outlined));
    await _pumpFrames(tester);

    expect(clipboardText, 'Hello there\nTitle');
    // Arabic locale: the confirmation reads "تم النسخ".
    expect(find.text('تم النسخ'), findsOneWidget);
  });

  testWidgets('a saved AI draft is restored into the composer',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'composer_draft:ai-chat': 'unsent ai draft',
    });

    final _FakeAiRepository repository = _FakeAiRepository();
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);

    await _pumpAiChatScreen(tester, container);

    expect(find.text('unsent ai draft'), findsOneWidget);
  });

  testWidgets(
      'new replies auto-scroll when near the bottom, never yank history',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository();
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);
    List<AiChatMessage> messages = List<AiChatMessage>.generate(
      20,
      (int i) => _message(
        'm$i',
        i.isEven ? AiMessageRole.user : AiMessageRole.assistant,
        'message number $i with enough text to fill the list',
      ),
    );
    container.read(aiChatProvider.notifier).state = messages;

    await _pumpAiChatScreen(tester, container);

    // Fix round, item 11: the list opens at the LAST message now, so
    // the newest message is visible right away.
    expect(
      find.text('message number 19 with enough text to fill the list'),
      findsOneWidget,
    );

    // Scroll back up to read history: fling toward the oldest replies
    // until the newest message leaves the viewport. A new reply
    // arriving while reading history must NOT yank the list: the
    // newest message stays off-screen.
    for (int i = 0; i < 4; i++) {
      await tester.fling(
        find.byType(ListView),
        const Offset(0, 800),
        1000,
      );
      await tester.pumpAndSettle();
    }
    expect(
      find.text('message number 19 with enough text to fill the list'),
      findsNothing,
    );

    final AiChatMessage appended = _message(
      'm20',
      AiMessageRole.assistant,
      'a fresh reply while scrolled up',
    );
    container.read(aiChatProvider.notifier).state = <AiChatMessage>[
      ...messages,
      appended,
    ];
    await tester.pumpAndSettle();
    expect(find.text('a fresh reply while scrolled up'), findsNothing);

    // Now scroll to the bottom: the newest message is visible…
    await tester.fling(find.byType(ListView), const Offset(0, -800), 1000);
    await tester.pumpAndSettle();
    await tester.fling(find.byType(ListView), const Offset(0, -800), 1000);
    await tester.pumpAndSettle();
    expect(find.text('a fresh reply while scrolled up'), findsOneWidget);

    // …and the next reply follows it: appending while near the bottom
    // keeps the newest message visible instead of letting the composer
    // cover it.
    messages = <AiChatMessage>[...messages, appended];
    final AiChatMessage second = _message(
      'm21',
      AiMessageRole.assistant,
      'second fresh reply at the bottom',
    );
    container.read(aiChatProvider.notifier).state = <AiChatMessage>[
      ...messages,
      second,
    ];
    await tester.pumpAndSettle();
    expect(find.text('second fresh reply at the bottom'), findsOneWidget);

    // Streaming growth follows the same rule: the reply grows and
    // stays visible.
    container.read(aiChatProvider.notifier).state = <AiChatMessage>[
      ...messages,
      second.copyWith(
        content: 'second fresh reply at the bottom — and it keeps growing',
        isStreaming: true,
      ),
    ];
    // Bounded pumps: the streaming spinner never settles.
    await _pumpFrames(tester);
    expect(
      find.text('second fresh reply at the bottom — and it keeps growing'),
      findsOneWidget,
    );
  });

  testWidgets(
      'opens at the last message even when the models load AFTER the saved history',
      (WidgetTester tester) async {
    // Fix round 2, item 2: the old jump ran exactly once, right after
    // the history restore — while the models were still loading the
    // screen showed a spinner instead of the list, so the scroll
    // controller had no clients, the jump silently no-opped, and the
    // flag was already spent: the chat opened at the oldest reply
    // (Ibrahim's phone test 4). The models here arrive 300 ms after
    // the history, so the jump must wait for the laid-out list.
    const AiChatHistoryStore store = AiChatHistoryStore();
    await store.save(
      List<AiChatMessage>.generate(
        20,
        (int i) => _message(
          'm$i',
          i.isEven ? AiMessageRole.user : AiMessageRole.assistant,
          'saved message number $i with enough text to fill the list',
        ),
      ),
    );

    final _DelayedModelsRepository repository = _DelayedModelsRepository();
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        aiRepositoryProvider.overrideWithValue(repository),
        aiChatProvider.overrideWith(
          (Ref ref) => AiChatNotifier(repository),
        ),
      ],
    );
    addTearDown(container.dispose);

    await _pumpAiChatScreen(tester, container);

    // The newest saved message is visible right away — not the oldest.
    expect(
      find.text('saved message number 19 with enough text to fill the list'),
      findsOneWidget,
    );
  });

  testWidgets('a saved AI dialogue is restored after a restart',
      (WidgetTester tester) async {
    // Round 4, item 36: leaving the app used to delete the whole
    // dialogue — it lived only in the provider's memory. Seed the
    // persisted history, then open the screen twice with a fresh
    // provider container each time (a simulated restart): the
    // dialogue must be there both times.
    const AiChatHistoryStore store = AiChatHistoryStore();
    await store.save(<AiChatMessage>[
      _message('u1', AiMessageRole.user, 'what is the capital of France?'),
      _message('a1', AiMessageRole.assistant, 'Paris.'),
    ]);

    final _FakeAiRepository repository = _FakeAiRepository();
    final ProviderContainer first = _containerWith(repository);
    addTearDown(first.dispose);
    await _pumpAiChatScreen(tester, first);
    expect(find.text('what is the capital of France?'), findsOneWidget);
    expect(find.text('Paris.'), findsOneWidget);

    // "Restart": a brand-new container (empty in-memory state) over
    // the same saved preferences. The old screen is unmounted first:
    // pumping a new tree over the old one would reuse the screen's
    // element (same widget type, same position), so its initState —
    // where the restore runs — would never fire again.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    final ProviderContainer second = _containerWith(repository);
    addTearDown(second.dispose);
    await _pumpAiChatScreen(tester, second);
    expect(find.text('what is the capital of France?'), findsOneWidget);
    expect(find.text('Paris.'), findsOneWidget);
  });

  testWidgets('new chat clears the persisted history',
      (WidgetTester tester) async {
    const AiChatHistoryStore store = AiChatHistoryStore();
    await store.save(<AiChatMessage>[
      _message('u1', AiMessageRole.user, 'old question'),
      _message('a1', AiMessageRole.assistant, 'old answer'),
    ]);

    final _FakeAiRepository repository = _FakeAiRepository();
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);
    await _pumpAiChatScreen(tester, container);
    expect(find.text('old question'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add_comment_outlined));
    await tester.pumpAndSettle();

    expect(find.text('old question'), findsNothing);
    // Without the clear, the old dialogue would be restored on the
    // next launch.
    expect(await store.load(), isEmpty);
  });
}
