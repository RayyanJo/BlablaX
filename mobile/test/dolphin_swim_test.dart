import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/theme/app_theme.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/widgets/dolphin_widgets.dart';
import 'package:blablax/features/chat/presentation/widgets/message_bubble.dart';
import 'package:blablax/features/chat/presentation/widgets/tailed_bubble.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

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
  group('DolphinSwimTrigger (item 53)', () {
    test('initial load never swims, even full of old dolphins', () {
      final DolphinSwimTrigger trigger = DolphinSwimTrigger();
      expect(
        trigger.shouldSwim(
          previous: null,
          current: <Message>[
            _msg('m1', type: MessageType.dolphin),
            _msg('m2', type: MessageType.dolphin),
          ],
        ),
        isFalse,
      );
    });

    test('a newly confirmed dolphin as the newest message swims once', () {
      final DolphinSwimTrigger trigger = DolphinSwimTrigger();
      trigger.shouldSwim(previous: null, current: <Message>[_msg('m1')]);
      expect(
        trigger.shouldSwim(
          previous: <Message>[_msg('m1')],
          current: <Message>[
            _msg('m1'),
            _msg('m2', type: MessageType.dolphin),
          ],
        ),
        isTrue,
      );
      // The same dolphin on the next rebuild must not swim again.
      expect(
        trigger.shouldSwim(
          previous: <Message>[_msg('m1'), _msg('m2')],
          current: <Message>[
            _msg('m1'),
            _msg('m2', type: MessageType.dolphin),
          ],
        ),
        isFalse,
      );
    });

    test(
        'an optimistic (sending) dolphin does not swim — the server '
        'confirmation carries a new id, so swimming on the optimistic '
        'one would swim twice for one send', () {
      final DolphinSwimTrigger trigger = DolphinSwimTrigger();
      trigger.shouldSwim(previous: null, current: <Message>[_msg('m1')]);
      expect(
        trigger.shouldSwim(
          previous: <Message>[_msg('m1')],
          current: <Message>[
            _msg('m1'),
            _msg('local-1',
                type: MessageType.dolphin, status: MessageStatus.sending),
          ],
        ),
        isFalse,
      );
      // ...but the confirmation of that same send does swim.
      expect(
        trigger.shouldSwim(
          previous: <Message>[
            _msg('m1'),
            _msg('local-1',
                type: MessageType.dolphin, status: MessageStatus.sending),
          ],
          current: <Message>[
            _msg('m1'),
            _msg('m2', type: MessageType.dolphin),
          ],
        ),
        isTrue,
      );
    });

    test('a failed dolphin never swims', () {
      final DolphinSwimTrigger trigger = DolphinSwimTrigger();
      trigger.shouldSwim(previous: null, current: <Message>[_msg('m1')]);
      expect(
        trigger.shouldSwim(
          previous: <Message>[_msg('m1')],
          current: <Message>[
            _msg('m1'),
            _msg('local-1',
                type: MessageType.dolphin, status: MessageStatus.failed),
          ],
        ),
        isFalse,
      );
    });

    test('pagination (older dolphins prepended) never swims', () {
      final DolphinSwimTrigger trigger = DolphinSwimTrigger();
      trigger.shouldSwim(
        previous: null,
        current: <Message>[_msg('m9'), _msg('m10')],
      );
      expect(
        trigger.shouldSwim(
          previous: <Message>[_msg('m9'), _msg('m10')],
          current: <Message>[
            _msg('m0', type: MessageType.dolphin),
            _msg('m9'),
            _msg('m10'),
          ],
        ),
        isFalse,
      );
    });
  });

  group('SwimmingDolphinOverlay (item 53)', () {
    testWidgets(
        'travels right-to-left across the full width, then '
        'finishes and calls onDone exactly once', (WidgetTester tester) async {
      int doneCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: Stack(
                children: <Widget>[
                  Positioned.fill(
                    child: SwimmingDolphinOverlay(
                      onDone: () => doneCount++,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      final Offset start = tester.getTopLeft(find.byType(DolphinLogo));
      // Near the right edge at the start (off-screen right, fading in).
      expect(start.dx, greaterThan(600));

      await tester.pump(const Duration(milliseconds: 800));
      final Offset mid = tester.getTopLeft(find.byType(DolphinLogo));
      // Well on its way left, and off the straight line — the sine
      // wave moves it vertically as well as horizontally.
      expect(mid.dx, lessThan(start.dx - 200));
      expect(mid.dy, isNot(start.dy));

      // Past the 1.8 s swim the overlay is done and removed by the
      // caller (onDone fires once, not per frame).
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(doneCount, 1);
    });

    testWidgets('the path spans the whole width', (WidgetTester tester) async {
      // Geometry check on the shared path function: at p=0 the dolphin
      // is off-screen right, at p=1 off-screen left, for any size.
      const double width = 390;
      const double height = 700;
      const double size = 170;
      final Offset start =
          SwimmingDolphinOverlay.pathPoint(0, width, height, size);
      final Offset end =
          SwimmingDolphinOverlay.pathPoint(1, width, height, size);
      expect(start.dx, greaterThanOrEqualTo(width));
      expect(end.dx + size, lessThanOrEqualTo(0));
      // The wave stays inside the screen vertically.
      for (double p = 0; p <= 1; p += 0.05) {
        final Offset at =
            SwimmingDolphinOverlay.pathPoint(p, width, height, size);
        expect(at.dy, greaterThan(0));
        expect(at.dy, lessThan(height));
      }
    });
  });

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
  });

  group('dolphin history entry is a minimal chip, not a sticker '
      '(item 62)', () {
    Future<void> pumpBubble(
      WidgetTester tester, {
      VoidCallback? onTapDolphin,
    }) async {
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
              onTapDolphin: onTapDolphin,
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

    testWidgets('tapping the chip calls onTapDolphin',
        (WidgetTester tester) async {
      bool tapped = false;
      await pumpBubble(tester, onTapDolphin: () => tapped = true);

      await tester.tap(find.byType(DolphinMessageChip));
      await tester.pump();
      expect(tapped, isTrue);
    });
  });

  group('swimming dolphin colour (item 62)', () {
    testWidgets(
        'the swim draws the approved BLUE logo asset and nothing '
        'teal', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: Stack(
                children: <Widget>[
                  Positioned.fill(
                    child: SwimmingDolphinOverlay(onDone: () {}),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      // Every image in the swim is the approved blue logo asset.
      final List<Image> images =
          tester.widgetList<Image>(find.byType(Image)).toList();
      expect(images, isNotEmpty);
      for (final Image image in images) {
        expect(
          (image.image as AssetImage).assetName,
          kDolphinLogoAsset,
        );
      }
      // No teal anywhere in the swim: the bubble-trail rings are the
      // approved blue (BlablaXColors.blue), not the teal accent.
      for (final Container container
          in tester.widgetList<Container>(find.byType(Container))) {
        final Decoration? decoration = container.decoration;
        if (decoration is BoxDecoration && decoration.border is Border) {
          final Border border = decoration.border as Border;
          for (final BorderSide side in <BorderSide>[
            border.top,
            border.left,
            border.right,
            border.bottom,
          ]) {
            expect(side.color, isNot(BlablaXColors.teal),
                reason: 'swim must be blue-only, no teal');
          }
        }
      }
    });

    test('the swim tokens are the approved Muse blue', () {
      expect(BlablaXColors.blue, const Color(0xFF2B7FFF));
      expect(kDolphinLogoAsset,
          'assets/images/blablax-logo-b-dolphin.png');
    });
  });
}
