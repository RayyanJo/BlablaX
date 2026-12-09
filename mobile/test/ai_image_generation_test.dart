import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/features/ai/data/models/ai_models.dart';
import 'package:blablax/features/ai/data/repositories/ai_repository.dart';
import 'package:blablax/features/ai/presentation/providers/ai_provider.dart';
import 'package:blablax/features/ai/presentation/screens/ai_image_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// AI image generation screen (Round 1, item 15).
///
/// - Empty prompt: the Generate button stays disabled.
/// - Success: the result preview + "Send to a chat" appear (the
///   preview image itself cannot load in widget tests — the test
///   HttpClient answers 400 — so the honest preview-fallback text is
///   expected instead of the pixels).
/// - Failure (quota / provider down): the server's real error message
///   is shown, never a fake image.

class _FakeAiRepository implements AiRepository {
  _FakeAiRepository({this.generateResult, this.generateError});

  final GeneratedImage? generateResult;
  final AppException? generateError;
  String? lastPrompt;
  AiImageSize? lastSize;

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
      const Stream<AiChatChunk>.empty();

  @override
  Future<AiUsage> getUsage() => throw UnimplementedError();

  @override
  Future<GeneratedImage> generateImage({
    required String prompt,
    required AiImageSize size,
  }) async {
    lastPrompt = prompt;
    lastSize = size;
    // A real generation takes seconds; a short delay keeps the
    // progress state observable in tests instead of racing past it.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (generateError != null) throw generateError!;
    return generateResult ??
        const GeneratedImage(
          mediaId: 'media-1',
          mediaUrl: 'https://example.invalid/preview.jpg',
          prompt: '',
        );
  }
}

Future<void> _pumpScreen(
  WidgetTester tester,
  _FakeAiRepository repository,
) async {
  // Tall viewport: the result (preview + send buttons) sits below the
  // fold in the ListView at the default 600px height, and lazily-built
  // rows do not exist until scrolled into view.
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() => tester.view.resetPhysicalSize());
  addTearDown(() => tester.view.resetDevicePixelRatio());
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        aiRepositoryProvider.overrideWithValue(repository),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: AiImageScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _enterPrompt(WidgetTester tester, String prompt) async {
  await tester.enterText(find.byType(TextField).first, prompt);
  await tester.pump();
}

void main() {
  testWidgets('Generate is disabled with an empty prompt',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository();
    await _pumpScreen(tester, repository);

    expect(find.text('Generate image'), findsOneWidget);
    final FilledButton button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('generateImageButton')),
    );
    expect(button.onPressed, isNull);
    expect(repository.lastPrompt, isNull);
  });

  testWidgets('generating shows elapsed time while waiting',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository();
    await _pumpScreen(tester, repository);
    await _enterPrompt(tester, 'a blue dolphin');

    await tester.tap(find.text('Generate image'));
    await tester.pump();
    // Progress state: the button label plus a legible elapsed-time
    // note, so a slow provider wait does not feel stuck.
    expect(find.text('Generating…'), findsOneWidget);
    expect(find.textContaining('Generating for 0s'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    // Once the image arrives the progress note is gone.
    expect(find.textContaining('Generating for'), findsNothing);
    expect(find.text('Send to a chat'), findsOneWidget);
  });

  testWidgets('successful generation shows the preview fallback and send button',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository(
      generateResult: const GeneratedImage(
        mediaId: 'media-1',
        mediaUrl: 'https://example.invalid/preview.jpg',
        prompt: 'a blue dolphin',
      ),
    );
    await _pumpScreen(tester, repository);
    await _enterPrompt(tester, 'a blue dolphin');

    await tester.tap(find.text('Generate image'));
    await tester.pump();
    // Progress state while the (fake) generation runs.
    expect(find.text('Generating…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    expect(repository.lastPrompt, 'a blue dolphin');
    expect(repository.lastSize, AiImageSize.square);
    // Widget tests cannot fetch the preview URL, so the screen's
    // honest fallback shows instead of pixels — and sending stays
    // available because the B2 mediaId is the source of truth.
    expect(
      find.text(
        'Preview unavailable — the image is saved and can still be sent to a chat.',
      ),
      findsOneWidget,
    );
    // The prompt shows twice: still in the input field, and as the
    // caption under the generated image.
    expect(find.text('a blue dolphin'), findsNWidgets(2));
    expect(find.text('Send to a chat'), findsOneWidget);
    expect(find.text('Generate another'), findsOneWidget);
  });

  testWidgets('portrait size is sent to the repository',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository();
    await _pumpScreen(tester, repository);
    await _enterPrompt(tester, 'a cat');

    await tester.tap(find.text('Portrait 768×1152'));
    await tester.pump();
    await tester.tap(find.text('Generate image'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    expect(repository.lastSize, AiImageSize.portrait);
  });

  testWidgets('quota error shows the server message, never a fake image',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository(
      generateError: const AppException(
        'Daily image generation limit reached (10/10 images used today). Try again tomorrow.',
        code: 'ai_image_error',
      ),
    );
    await _pumpScreen(tester, repository);
    await _enterPrompt(tester, 'a cat');

    await tester.tap(find.text('Generate image'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    expect(
      find.text(
        'Daily image generation limit reached (10/10 images used today). Try again tomorrow.',
      ),
      findsOneWidget,
    );
    expect(find.text('Send to a chat'), findsNothing);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('provider outage shows the server message',
      (WidgetTester tester) async {
    final _FakeAiRepository repository = _FakeAiRepository(
      generateError: const AppException(
        'Image generation is temporarily unavailable (provider returned 503). Please try again.',
        code: 'ai_image_error',
      ),
    );
    await _pumpScreen(tester, repository);
    await _enterPrompt(tester, 'a cat');

    await tester.tap(find.text('Generate image'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    expect(
      find.text(
        'Image generation is temporarily unavailable (provider returned 503). Please try again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Send to a chat'), findsNothing);
  });
}
