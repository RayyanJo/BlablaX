import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/features/memory/presentation/widgets/guest_link_sheet.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

import 'memory_fake_repository.dart';

void _mockClipboard(WidgetTester tester, void Function(String? text) onSet) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (MethodCall methodCall) async {
      if (methodCall.method == 'Clipboard.setData') {
        onSet((methodCall.arguments as Map)['text'] as String?);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
}

Future<void> _pumpHost(
  WidgetTester tester,
  FakeMemoryRepository repo,
) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => FilledButton(
              key: const Key('openGuestLinkButton'),
              onPressed: () => GuestLinkSheet.show(
                context,
                conversationId: 'conv-1',
                repository: repo,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('guest link sheet shows url, copies it, revokes it',
      (WidgetTester tester) async {
    final repo = FakeMemoryRepository();
    String? copied;
    _mockClipboard(tester, (String? text) => copied = text);
    await _pumpHost(tester, repo);

    await tester.tap(find.byKey(const Key('openGuestLinkButton')));
    await tester.pumpAndSettle();

    expect(repo.createGuestLinkCalls, 1);
    expect(find.byKey(const Key('guestLinkUrl')), findsOneWidget);
    expect(
      find.text('https://blablax-we.onrender.com/api/v1/guest/tok-1'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Anyone with this link can read this conversation in their browser — read-only, no account needed.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('copyGuestLinkButton')));
    await tester.pump();
    expect(copied, 'https://blablax-we.onrender.com/api/v1/guest/tok-1');

    await tester.tap(find.byKey(const Key('revokeGuestLinkButton')));
    await tester.pump();
    await tester.pump();
    expect(repo.revokeGuestLinkCalls, 1);
    // Revoke uses the server-returned id, not the token.
    expect(repo.lastRevokedId, 'gl-1');
    expect(find.byKey(const Key('guestLinkRevoked')), findsOneWidget);
  });

  testWidgets('guest link creation failure shows a snackbar, no sheet',
      (WidgetTester tester) async {
    final repo = FakeMemoryRepository(
      guestLinkError: const AppException('Could not create a guest link.'),
    );
    await _pumpHost(tester, repo);

    await tester.tap(find.byKey(const Key('openGuestLinkButton')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('guestLinkUrl')), findsNothing);
    expect(
      find.text(
        'Could not create the link: Could not create a guest link.',
      ),
      findsOneWidget,
    );
  });
}
