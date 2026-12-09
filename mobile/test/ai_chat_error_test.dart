import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/features/ai/data/models/ai_models.dart';
import 'package:blablax/features/ai/data/repositories/ai_repository.dart';
import 'package:blablax/features/ai/presentation/providers/ai_provider.dart';
import 'package:blablax/features/ai/presentation/screens/ai_chat_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// AI chat error bubbles (live report 2026-12-09 09:36).
///
/// "مرحبا" failed 4 times with the same generic bubble while the
/// backend was actually returning the real reason via SSE
/// `event: error`. The generic text is the bug: the reason was
/// swallowed between the repository and the screen.
///
/// (a) An SSE error with a specific reason (daily limit) must show
///     the correct Arabic message, not the generic one.
/// (b) A failed AI bubble must offer a retry button that resends the
///     same user message (via the existing editAndResend path).

class _FakeAiRepository implements AiRepository {
  /// Error thrown by the NEXT sendChatMessage call (null = success).
  AppException? nextError;

  /// Prompts actually sent, in order — proves a retry resends.
  final List<String> sentPrompts = <String>[];

  /// Reply streamed on success.
  String nextReply = 'أهلاً';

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
  }) async* {
    sentPrompts.add(history.last.content);
    final AppException? error = nextError;
    nextError = null;
    if (error != null) throw error;
    yield AiChatChunk(text: nextReply);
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

Future<void> _pumpFrames(WidgetTester tester) async {
  for (int i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('a daily-limit SSE error shows the Arabic daily-limit message',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository()
      ..nextError = const AppException(
        'Free-tier daily AI request limit reached (50/50 requests today). '
        'It resets at midnight UTC; the admin can raise AI_FREE_TIER_DAILY_REQUESTS.',
        code: 'ai_daily_limit',
      );
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);

    await _pumpAiChatScreen(tester, container);
    await container
        .read(aiChatProvider.notifier)
        .sendMessage(content: 'مرحبا', modelId: 'm1');
    await _pumpFrames(tester);

    // The specific reason, in Arabic — not the generic bubble text.
    expect(find.textContaining('الحد اليومي'), findsOneWidget);
    expect(
      find.text('تعذّر تحميل رد الذكاء الاصطناعي — تحقق من الاتصال وحاول مجدداً.'),
      findsNothing,
    );
  });

  testWidgets('a rate-limit SSE error shows the Arabic retry-soon message',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository()
      ..nextError = const AppException(
        'AI rate limit exceeded. Retry after 30s.',
        code: 'ai_rate_limit',
      );
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);

    await _pumpAiChatScreen(tester, container);
    await container
        .read(aiChatProvider.notifier)
        .sendMessage(content: 'مرحبا', modelId: 'm1');
    await _pumpFrames(tester);

    expect(find.textContaining('انتظر'), findsOneWidget);
    expect(
      find.text('تعذّر تحميل رد الذكاء الاصطناعي — تحقق من الاتصال وحاول مجدداً.'),
      findsNothing,
    );
  });

  testWidgets('a monthly-quota SSE error shows the Arabic monthly message, not the daily one',
      (WidgetTester tester) async {
    // Escalation 2026-12-09: all models fail for Ibrahim's account
    // while probe accounts work — the 500K/month free-plan quota is
    // a prime suspect, and it must read as monthly, never as daily.
    final _FakeAiRepository repository = _FakeAiRepository()
      ..nextError = const AppException(
        'Monthly token quota exceeded for plan "free".',
        code: 'ai_token_quota_monthly',
      );
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);

    await _pumpAiChatScreen(tester, container);
    await container
        .read(aiChatProvider.notifier)
        .sendMessage(content: 'مرحبا', modelId: 'm1');
    await _pumpFrames(tester);

    expect(find.textContaining('الحد الشهري'), findsOneWidget);
    expect(find.textContaining('الحد اليومي'), findsNothing);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
  });

  testWidgets('a network failure shows the Arabic connection message, with retry',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository()
      ..nextError = const AppException(
        'The AI stream was interrupted before the reply finished. Check your connection and try again.',
        code: 'ai_network',
      );
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);

    await _pumpAiChatScreen(tester, container);
    await container
        .read(aiChatProvider.notifier)
        .sendMessage(content: 'مرحبا', modelId: 'm1');
    await _pumpFrames(tester);

    expect(find.textContaining('مشكلة في الاتصال'), findsOneWidget);
    expect(
      find.text('تعذّر تحميل رد الذكاء الاصطناعي — تحقق من الاتصال وحاول مجدداً.'),
      findsNothing,
    );
    expect(find.text('إعادة المحاولة'), findsOneWidget);
  });

  testWidgets('a failed AI bubble offers retry, and retry resends the same prompt',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository()
      ..nextError = const AppException(
        'All free-tier AI providers failed, so no reply was generated.',
        code: 'ai_provider_down',
      )
      ..nextReply = 'أهلاً، كيف أقدر أساعدك؟';
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);

    await _pumpAiChatScreen(tester, container);
    await container
        .read(aiChatProvider.notifier)
        .sendMessage(content: 'مرحبا', modelId: 'm1');
    await _pumpFrames(tester);

    // Provider-down reason in Arabic, plus a retry button.
    expect(find.textContaining('غير متاح'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    expect(repository.sentPrompts, <String>['مرحبا']);

    // Retry: the same prompt goes out again and this time succeeds.
    await tester.tap(find.text('إعادة المحاولة'));
    await _pumpFrames(tester);

    expect(repository.sentPrompts, <String>['مرحبا', 'مرحبا']);
    expect(find.text('أهلاً، كيف أقدر أساعدك؟'), findsOneWidget);
    // The failed bubble (and its retry button) are gone.
    expect(find.text('إعادة المحاولة'), findsNothing);
  });

  testWidgets('an unknown error still shows the generic message, with retry',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository()
      ..nextError = const AppException('AI gateway error.', code: 'ai_error');
    final ProviderContainer container = _containerWith(repository);
    addTearDown(container.dispose);

    await _pumpAiChatScreen(tester, container);
    await container
        .read(aiChatProvider.notifier)
        .sendMessage(content: 'مرحبا', modelId: 'm1');
    await _pumpFrames(tester);

    expect(
      find.text('تعذّر تحميل رد الذكاء الاصطناعي — تحقق من الاتصال وحاول مجدداً.'),
      findsOneWidget,
    );
    expect(find.text('إعادة المحاولة'), findsOneWidget);
  });
}
