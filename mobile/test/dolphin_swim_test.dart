import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/theme/app_theme.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/widgets/dolphin_widgets.dart';
import 'package:blablax/features/chat/presentation/widgets/message_bubble.dart';
import 'package:blablax/features/chat/presentation/widgets/tailed_bubble.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

// Fix round 2026-12-09, item 4: the dolphin button, the full-screen
// swim, the swimming loading indicator and the swim trigger are
// REMOVED from the app. This file keeps only what still exists: the
// brand logo (DolphinLogo) and the static history chip for old
// dolphin messages (DolphinMessageChip). The old trigger/overlay
// tests were deleted with the widgets they covered.

Message _msg(
  String id, {
  MessageType type = MessageType.text,
  MessageStatus status = MessageStatus.sent,
  String text = 'hello',
}) {
  return Message(
    id: id,
    conversationId: 'c1',
    senderId: 'u2',
    type: type,
    text: type == MessageType.text ? text : null,
    createdAt: DateTime(2026, 12, 3, 10, 0),
    status: status,
  );
}

void main() {
  group('DolphinLogo picks its variant by theme (rebrand 2026-12-09)',
      () {
    Future<List<String>> pumpStill(
      WidgetTester tester,
      ThemeData theme,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: Center(child: DolphinLogo(size: 120)),
          ),
        ),
      );
      await tester.pump();
      return tester
          .widgetList<Image>(find.byType(Image))
          .map((Image image) => (image.image as AssetImage).assetName)
          .toList();
    }

    test('the in-app logo assets are the new B logo, blue + white',
        () {
      expect(
        kDolphinLogoAsset,
        'assets/images/blablax-logo-b-dolphin.png',
      );
      expect(
        kDolphinLogoWhiteAsset,
        'assets/images/blablax-logo-b-dolphin-white.png',
      );
    });

    testWidgets(
        'light theme: the BLUE logo (visible on the clean light '
        'background)', (WidgetTester tester) async {
      final List<String> assets = await pumpStill(tester, AppTheme.lightTheme);
      expect(assets, contains(kDolphinLogoAsset));
    });

    testWidgets(
        'dark theme: the WHITE logo (white B, dolphin shows the dark '
        'background through the hole)',
        (WidgetTester tester) async {
      final List<String> assets = await pumpStill(tester, AppTheme.darkTheme);
      expect(assets, contains(kDolphinLogoWhiteAsset));
    });

    test('the brand blue token is the approved Muse blue', () {
      expect(BlablaXColors.blue, const Color(0xFF2B7FFF));
    });
  });

  group('dolphin history entry is a minimal STATIC chip, not a sticker '
      '(item 62, animation removed in fix round 2026-12-09, item 4)', () {
    Future<void> pumpBubble(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: MessageBubble(
              message: _msg('m1', type: MessageType.dolphin),
              isMine: true,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('renders the chip with the Dolphin label — no big image',
        (WidgetTester tester) async {
      await pumpBubble(tester);

      expect(find.byType(DolphinMessageChip), findsOneWidget);
      expect(find.text('Dolphin'), findsOneWidget);
      // No bubble chrome around a dolphin message.
      expect(find.byType(TailedBubble), findsNothing);
      // The only image is the chip's tiny 18 px glyph: nothing sits
      // in the list like a sticker.
      final List<Image> images =
          tester.widgetList<Image>(find.byType(Image)).toList();
      expect(images, isNotEmpty);
      for (final Image image in images) {
        expect(image.width, lessThanOrEqualTo(24));
        expect(
          (image.image as AssetImage).assetName,
          kDolphinLogoAsset,
        );
      }
    });

    testWidgets('tapping the chip does nothing — no replay, no animation',
        (WidgetTester tester) async {
      await pumpBubble(tester);

      await tester.tap(find.byType(DolphinMessageChip));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      // The chip is still exactly as it was; nothing appeared.
      expect(find.byType(DolphinMessageChip), findsOneWidget);
      expect(find.text('Dolphin'), findsOneWidget);
      expect(find.byType(TailedBubble), findsNothing);
    });
  });
}
