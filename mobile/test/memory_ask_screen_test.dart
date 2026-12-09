import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/features/memory/presentation/screens/memory_ask_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

import 'memory_fake_repository.dart';

Future<void> _pump(
  WidgetTester tester,
  FakeMemoryRepository repo,
  MemoryAskSource source,
) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: MemoryAskScreen(
          sourceId: 'src-1',
          source: source,
          repository: repo,
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('import ask: question returns answer with tappable citation',
      (WidgetTester tester) async {
    final repo = FakeMemoryRepository();
    await _pump(tester, repo, MemoryAskSource.import);

    // No opt-in gate for imports.
    expect(find.byKey(const Key('optInCard')), findsNothing);

    await tester.enterText(
      find.byKey(const Key('askQuestionField')),
      'When do they meet?',
    );
    await tester.tap(find.byKey(const Key('askButton')));
    await tester.pump();
    await tester.pump();

    expect(repo.askCalls, 1);
    expect(repo.lastAskImportId, 'src-1');
    expect(repo.lastAskConversationId, isNull);
    expect(repo.lastAskQuestion, 'When do they meet?');
    expect(find.byKey(const Key('askAnswer')), findsOneWidget);
    expect(find.text('They agreed to meet on Friday.'), findsOneWidget);
    expect(find.text('Let us meet on Friday at 5.'), findsOneWidget);

    // Tapping the citation shows snippet, sender and date.
    await tester.tap(find.byKey(const Key('citation-m1')));
    await tester.pumpAndSettle();
    expect(find.text('Ahmad'), findsWidgets);
    expect(find.text('Let us meet on Friday at 5.'), findsWidgets);
    // The date appears both in the list subtitle and in the dialog.
    expect(find.textContaining('5/12/2026'), findsWidgets);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('live conversation: opt-in gate blocks asking until enabled',
      (WidgetTester tester) async {
    final repo = FakeMemoryRepository();
    await _pump(tester, repo, MemoryAskSource.conversation);

    expect(find.byKey(const Key('optInCard')), findsOneWidget);
    // The question field is disabled while opt-in is off.
    expect(
      tester.widget<TextField>(find.byKey(const Key('askQuestionField')))
          .enabled,
      isFalse,
    );

    await tester.tap(find.byKey(const Key('enableOptInButton')));
    await tester.pump();
    await tester.pump();

    expect(repo.optInCalls, 1);
    expect(repo.lastOptInEnabled, isTrue);
    expect(find.byKey(const Key('optInOnChip')), findsOneWidget);
    expect(find.text('AI can read this conversation'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(const Key('askQuestionField')))
          .enabled,
      isTrue,
    );

    await tester.enterText(
      find.byKey(const Key('askQuestionField')),
      'What did we decide?',
    );
    await tester.tap(find.byKey(const Key('askButton')));
    await tester.pump();
    await tester.pump();
    expect(repo.lastAskConversationId, 'src-1');
    expect(find.byKey(const Key('askAnswer')), findsOneWidget);
  });

  testWidgets('ask failure shows the honest server error',
      (WidgetTester tester) async {
    final repo = FakeMemoryRepository(
      askError: const AppException('The AI service is unavailable.'),
    );
    await _pump(tester, repo, MemoryAskSource.import);

    await tester.enterText(
      find.byKey(const Key('askQuestionField')),
      'Hello?',
    );
    await tester.tap(find.byKey(const Key('askButton')));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('askError')), findsOneWidget);
    expect(find.text('The AI service is unavailable.'), findsOneWidget);
    expect(find.byKey(const Key('askAnswer')), findsNothing);
  });

  testWidgets('empty question is not sent', (WidgetTester tester) async {
    final repo = FakeMemoryRepository();
    await _pump(tester, repo, MemoryAskSource.import);
    await tester.tap(find.byKey(const Key('askButton')));
    await tester.pump();
    expect(repo.askCalls, 0);
  });
}
