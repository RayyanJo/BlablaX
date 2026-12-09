import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/features/memory/data/models/memory_models.dart';
import 'package:blablax/features/memory/data/repositories/memory_repository.dart';
import 'package:blablax/features/memory/presentation/screens/memory_import_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

import 'memory_fake_repository.dart';

Future<void> _pump(
  WidgetTester tester,
  FakeMemoryRepository repo, {
  Future<MemoryImportFile?> Function()? pickFile,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: MemoryImportScreen(
          repository: repo,
          pickFile: pickFile ?? (() async => fakeTxtFile()),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('upload button stays disabled until file + rights checkbox',
      (WidgetTester tester) async {
    final repo = FakeMemoryRepository(imports: const <MemoryImport>[]);
    await _pump(tester, repo);

    final Finder uploadButton = find.byKey(const Key('uploadImportButton'));
    expect(tester.widget<FilledButton>(uploadButton).onPressed, isNull);

    // Pick a file: still disabled without the checkbox.
    await tester.tap(find.byKey(const Key('pickTxtFileButton')));
    await tester.pump();
    expect(find.text('chat.txt'), findsOneWidget);
    expect(tester.widget<FilledButton>(uploadButton).onPressed, isNull);

    // Check the rights box: now enabled.
    await tester.tap(find.byKey(const Key('confirmRightsCheckbox')));
    await tester.pump();
    expect(tester.widget<FilledButton>(uploadButton).onPressed, isNotNull);
  });

  testWidgets('successful upload shows message count and participants',
      (WidgetTester tester) async {
    final repo = FakeMemoryRepository(imports: const <MemoryImport>[]);
    await _pump(tester, repo);

    await tester.tap(find.byKey(const Key('pickTxtFileButton')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirmRightsCheckbox')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('uploadImportButton')));
    await tester.pump();
    await tester.pump();

    expect(repo.importCalls, 1);
    expect(find.byKey(const Key('importResult')), findsOneWidget);
    expect(find.text('Imported 42 messages'), findsOneWidget);
    expect(find.text('Participants: Ahmad, Sara'), findsOneWidget);
  });

  testWidgets('corrupt export shows the honest server error',
      (WidgetTester tester) async {
    final repo = FakeMemoryRepository(
      imports: const <MemoryImport>[],
      importError: const AppException(
        'Could not parse this file as a WhatsApp export.',
      ),
    );
    await _pump(tester, repo);

    await tester.tap(find.byKey(const Key('pickTxtFileButton')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirmRightsCheckbox')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('uploadImportButton')));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('importError')), findsOneWidget);
    expect(
      find.text(
        'Import failed: Could not parse this file as a WhatsApp export.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('importResult')), findsNothing);
  });

  testWidgets('import list shows imports and deletes one after confirm',
      (WidgetTester tester) async {
    final repo = FakeMemoryRepository(
      imports: <MemoryImport>[
        const MemoryImport(id: 'imp-1', title: 'Family', messageCount: 42),
        const MemoryImport(id: 'imp-2', title: 'Work', messageCount: 7),
      ],
    );
    await _pump(tester, repo);

    expect(find.text('Family'), findsOneWidget);
    expect(find.text('Work'), findsOneWidget);

    await tester.tap(find.byKey(const Key('delete-import-imp-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump();

    expect(repo.deleteImportCalls, 1);
    expect(find.text('Family'), findsNothing);
    expect(find.text('Work'), findsOneWidget);
  });

  testWidgets('empty import list shows the honest empty state',
      (WidgetTester tester) async {
    final repo = FakeMemoryRepository(imports: const <MemoryImport>[]);
    await _pump(tester, repo);
    expect(
      find.text(
        'No imports yet — import a WhatsApp export to ask it questions.',
      ),
      findsOneWidget,
    );
  });
}
