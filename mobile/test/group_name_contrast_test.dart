import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/theme/app_theme.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/groups/presentation/screens/group_detail_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

// Fix round 2026-12-09, item 5: in LIGHT mode the group name
// disappeared — its text colour matched the background. The group
// name now carries an explicit theme-aware colour (onSurface) in
// the group detail screen's AppBar title + header tile, and in the
// chat header. These tests pin the contrast: the rendered name must
// be dark-on-light (and light-on-dark) at WCAG AA for normal text
// (ratio >= 4.5), in both themes.

class _FakeConversationsNotifier extends ConversationsNotifier {
  _FakeConversationsNotifier(this._conversations);

  final List<Conversation> _conversations;

  @override
  Future<List<Conversation>> build() async => _conversations;
}

/// WCAG contrast ratio between two colours (1.0 = identical).
double _contrast(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  final double light = math.max(la, lb);
  final double dark = math.min(la, lb);
  return (light + 0.05) / (dark + 0.05);
}

void main() {
  group('group name contrast (fix round 2026-12-09, item 5)', () {
    Future<void> pumpGroup(
      WidgetTester tester,
      ThemeData theme,
    ) async {
      final Conversation group = Conversation(
        id: 'g1',
        title: 'Test',
        isGroup: true,
        updatedAt: DateTime(2026, 12, 9, 10, 0),
        participantIds: const <String>['u1', 'u2'],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            conversationsProvider.overrideWith(
              () => _FakeConversationsNotifier(<Conversation>[group]),
            ),
          ],
          child: MaterialApp(
            theme: theme,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: const GroupDetailScreen(groupId: 'g1'),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('light mode: AppBar title is dark on the light bar',
        (WidgetTester tester) async {
      await pumpGroup(tester, AppTheme.lightTheme);

      final Finder title = find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Test'),
      );
      expect(title, findsOneWidget);
      final Color? color = tester.widget<Text>(title).style?.color;
      expect(color, isNotNull, reason: 'the title must pin its colour');
      expect(color, Theme.of(tester.element(title)).colorScheme.onSurface);
      expect(
        _contrast(color!, BlablaXColors.backgroundLight),
        greaterThanOrEqualTo(4.5),
        reason: 'group name must stay readable in light mode',
      );
    });

    testWidgets('light mode: header tile title is dark on the light body',
        (WidgetTester tester) async {
      await pumpGroup(tester, AppTheme.lightTheme);

      final Finder title = find.descendant(
        of: find.byType(ListView),
        matching: find.text('Test'),
      );
      expect(title, findsOneWidget);
      final Color? color = tester.widget<Text>(title).style?.color;
      expect(color, isNotNull, reason: 'the title must pin its colour');
      expect(
        _contrast(color!, BlablaXColors.backgroundLight),
        greaterThanOrEqualTo(4.5),
        reason: 'group name must stay readable in light mode',
      );
    });

    testWidgets('dark mode: AppBar title is light on the dark bar',
        (WidgetTester tester) async {
      await pumpGroup(tester, AppTheme.darkTheme);

      final Finder title = find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Test'),
      );
      expect(title, findsOneWidget);
      final Color? color = tester.widget<Text>(title).style?.color;
      expect(color, isNotNull, reason: 'the title must pin its colour');
      expect(
        _contrast(color!, BlablaXColors.backgroundDark),
        greaterThanOrEqualTo(4.5),
        reason: 'group name must stay readable in dark mode',
      );
    });

    testWidgets('dark mode: header tile title is light on the dark body',
        (WidgetTester tester) async {
      await pumpGroup(tester, AppTheme.darkTheme);

      final Finder title = find.descendant(
        of: find.byType(ListView),
        matching: find.text('Test'),
      );
      expect(title, findsOneWidget);
      final Color? color = tester.widget<Text>(title).style?.color;
      expect(color, isNotNull, reason: 'the title must pin its colour');
      expect(
        _contrast(color!, BlablaXColors.backgroundDark),
        greaterThanOrEqualTo(4.5),
        reason: 'group name must stay readable in dark mode',
      );
    });
  });
}
