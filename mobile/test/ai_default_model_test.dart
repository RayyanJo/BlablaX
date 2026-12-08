import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/features/ai/data/models/ai_models.dart';
import 'package:blablax/features/ai/data/repositories/ai_repository.dart';
import 'package:blablax/features/ai/presentation/providers/ai_provider.dart';
import 'package:blablax/features/ai/presentation/screens/ai_chat_screen.dart';
import 'package:blablax/features/settings/data/sound_service.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

AiModel _model(String id, String displayName) => AiModel(
      id: id,
      provider: 'groq',
      displayName: displayName,
      description: '',
      contextWindow: 0,
      supportsStreaming: true,
      supportsVision: false,
      isPremium: false,
    );

/// Fake repository that records which model a chat turn was sent with.
/// Its model list mirrors the live GET /ai/models order: the dead
/// `gemini-2.5-flash` first, the working Qwen model second.
class _CapturingAiRepository implements AiRepository {
  String? lastSentModelId;

  @override
  Future<List<AiModel>> listModels() async => <AiModel>[
        _model('gemini-2.5-flash', 'Gemini 2.5 Flash'),
        _model('qwen/qwen3.8-27b', 'Qwen3 8B'),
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
  }) {
    lastSentModelId = modelId;
    return Stream<String>.value('مرحبا');
  }

  @override
  Future<AiUsage> getUsage() => throw UnimplementedError();

  @override
  Future<GeneratedImage> generateImage({
    required String prompt,
    required AiImageSize size,
  }) =>
      throw UnimplementedError();
}

class _NoopPlayer implements SoundPlayer {
  @override
  Future<void> play(String asset) async {}
}

void main() {
  group('defaultModelId', () {
    test('prefers qwen when present even when it is not first', () {
      expect(
        defaultModelId(<AiModel>[
          _model('gemini-2.5-flash', 'Gemini 2.5 Flash'),
          _model('qwen/qwen3.8-27b', 'Qwen3 8B'),
        ]),
        'qwen/qwen3.8-27b',
      );
    });

    test('falls back to the first model when qwen is absent', () {
      expect(
        defaultModelId(<AiModel>[
          _model('gpt-oss-120b', 'GPT-OSS 120B'),
          _model('deepseek-v4.1-flash', 'DeepSeek V4.1 Flash'),
        ]),
        'gpt-oss-120b',
      );
    });

    test('returns null for an empty list, never a hardcoded id', () {
      expect(defaultModelId(const <AiModel>[]), isNull);
    });
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
      'a new AI chat defaults to the working Qwen model, not the dead first-listed Gemini model',
      (WidgetTester tester) async {
    final _CapturingAiRepository repository = _CapturingAiRepository();
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        aiRepositoryProvider.overrideWithValue(repository),
        aiChatProvider.overrideWith(
          (Ref ref) => AiChatNotifier(repository),
        ),
        soundServiceProvider.overrideWithValue(
          AppSoundService(player: _NoopPlayer(), isEnabled: () => false),
        ),
      ],
    );
    addTearDown(container.dispose);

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

    // The model selector shows the model that will actually be used.
    expect(find.text('Qwen3 8B'), findsOneWidget);
    expect(find.text('Gemini 2.5 Flash'), findsNothing);

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // The turn was sent with Qwen — the old behaviour sent it with
    // gemini-2.5-flash (dead: Gemini 402, OpenRouter key dead), so the
    // user got an error / no reply.
    expect(repository.lastSentModelId, 'qwen/qwen3.8-27b');
    expect(find.text('مرحبا'), findsOneWidget);
  });

  testWidgets('an explicit model choice still wins over the default',
      (WidgetTester tester) async {
    final _CapturingAiRepository repository = _CapturingAiRepository();
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        aiRepositoryProvider.overrideWithValue(repository),
        aiChatProvider.overrideWith(
          (Ref ref) => AiChatNotifier(repository),
        ),
        soundServiceProvider.overrideWithValue(
          AppSoundService(player: _NoopPlayer(), isEnabled: () => false),
        ),
        // The user explicitly picked Gemini in the selector.
        selectedModelIdProvider.overrideWith((Ref ref) => 'gemini-2.5-flash'),
      ],
    );
    addTearDown(container.dispose);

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

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(repository.lastSentModelId, 'gemini-2.5-flash');
  });
}
