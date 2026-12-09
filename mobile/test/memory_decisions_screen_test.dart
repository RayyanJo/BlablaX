import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/memory/data/models/memory_models.dart';
import 'package:blablax/features/memory/presentation/screens/memory_decisions_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

import 'memory_fake_repository.dart';

Future<void> _pump(WidgetTester tester, FakeMemoryRepository repo) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: MemoryDecisionsScreen(
          conversationId: 'conv-1',
          repository: repo,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

List<MemoryDecision> _seed() => <MemoryDecision>[
      const MemoryDecision(
        id: 'd1',
        text: 'Ship on Monday',
        kind: 'decision',
        createdBy: 'u1',
      ),
      MemoryDecision(
        id: 'd2',
        text: 'Call the bank',
        kind: 'appointment',
        dueAt: DateTime(2026, 12, 12, 10, 0),
        createdBy: 'u1',
      ),
    ];

void main() {
  testWidgets('board lists decisions and appointments with due dates',
      (WidgetTester tester) async {
    final repo = FakeMemoryRepository(decisions: _seed());
    await _pump(tester, repo);

    expect(find.text('Ship on Monday'), findsOneWidget);
    expect(find.text('Call the bank'), findsOneWidget);
    expect(find.text('Appointment · 12/12/2026'), findsOneWidget);
    expect(find.text('Decision'), findsOneWidget);
  });

  testWidgets('extract button calls POST extract, not GET decisions',
      (WidgetTester tester) async {
    final repo = FakeMemoryRepository(decisions: _seed());
    await _pump(tester, repo);
    final int listBefore = repo.listDecisionsCalls;

    await tester.tap(find.byKey(const Key('extractDecisionsButton')));
    await tester.pump();
    await tester.pump();

    expect(repo.extractDecisionsCalls, 1);
    // GET is only the board display: extraction must not re-fetch it.
    expect(repo.listDecisionsCalls, listBefore);
    expect(find.text('Ship on Monday'), findsOneWidget);
  });

  testWidgets('add decision via dialog', (WidgetTester tester) async {
    final repo = FakeMemoryRepository(decisions: _seed());
    await _pump(tester, repo);

    await tester.tap(find.byKey(const Key('addDecisionButton')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('decisionTextField')),
      'Buy the tickets',
    );
    await tester.tap(find.byKey(const Key('saveDecisionButton')));
    await tester.pumpAndSettle();

    expect(repo.createDecisionCalls, 1);
    expect(find.text('Buy the tickets'), findsOneWidget);
  });

  testWidgets('edit then delete a decision', (WidgetTester tester) async {
    final repo = FakeMemoryRepository(decisions: _seed());
    await _pump(tester, repo);

    // Edit d1.
    await tester.tap(find.byIcon(Icons.edit_outlined).first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('decisionTextField')),
      'Ship on Tuesday',
    );
    await tester.tap(find.byKey(const Key('saveDecisionButton')));
    await tester.pumpAndSettle();
    expect(repo.updateDecisionCalls, 1);
    expect(find.text('Ship on Tuesday'), findsOneWidget);
    expect(find.text('Ship on Monday'), findsNothing);

    // Delete it (confirm dialog).
    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(repo.deleteDecisionCalls, 1);
    expect(find.text('Ship on Tuesday'), findsNothing);
  });

  testWidgets('empty board shows the honest empty state',
      (WidgetTester tester) async {
    final repo = FakeMemoryRepository(decisions: const <MemoryDecision>[]);
    await _pump(tester, repo);
    expect(
      find.text(
        'No decisions yet — add one, or extract them automatically.',
      ),
      findsOneWidget,
    );
  });
}
