import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/notifications/foreground_push_banner.dart';
import 'package:blablax/core/notifications/push_notification_service.dart';

RemoteMessage _message({
  String? conversationId,
  String title = 'Demo',
  String body = 'Hello from the test group',
}) {
  return RemoteMessage(
    data: <String, dynamic>{
      if (conversationId != null) 'conversationId': conversationId,
    },
    notification: RemoteNotification(title: title, body: body),
  );
}

Future<void> _pumpApp(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      // Same root overlay as the real app (see app.dart): the banner is
      // inserted here, above the Navigator.
      builder: (BuildContext context, Widget? child) {
        return Overlay(
          key: rootOverlayKey,
          initialEntries: <OverlayEntry>[
            OverlayEntry(
              builder: (BuildContext context) =>
                  child ?? const SizedBox.shrink(),
            ),
          ],
        );
      },
      home: const Scaffold(body: Center(child: Text('home'))),
    ),
  );
  await tester.pump();
}

void main() {
  setUp(PushNotificationService.resetForTest);
  tearDown(PushNotificationService.resetForTest);

  group('ForegroundPushBanner widget', () {
    testWidgets('renders title and body', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ForegroundPushBanner(
              title: 'Demo',
              body: 'Hello from the test group',
              onTap: () {},
              onDismiss: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Demo'), findsOneWidget);
      expect(find.text('Hello from the test group'), findsOneWidget);
    });

    testWidgets('tapping the banner calls onTap', (WidgetTester tester) async {
      bool tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ForegroundPushBanner(
              title: 'Demo',
              body: 'Hello',
              onTap: () => tapped = true,
              onDismiss: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Hello'));
      expect(tapped, isTrue);
    });

    testWidgets('close button calls onDismiss', (WidgetTester tester) async {
      bool dismissed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ForegroundPushBanner(
              title: 'Demo',
              body: 'Hello',
              onTap: () {},
              onDismiss: () => dismissed = true,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byIcon(Icons.close));
      expect(dismissed, isTrue);
    });
  });

  group('showForegroundMessage — top banner (BUG C)', () {
    testWidgets('shows a top banner for a foreground push',
        (WidgetTester tester) async {
      await _pumpApp(tester);
      PushNotificationService.showForegroundMessage(
        _message(conversationId: 'c-other'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Demo'), findsOneWidget);
      expect(find.text('Hello from the test group'), findsOneWidget);
      // No bottom SnackBar is used for foreground pushes.
      expect(find.byType(SnackBar), findsNothing);
      // Let the auto-dismiss timer fire so no timer is pending at
      // the end of the test.
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
    });

    testWidgets('tapping the banner opens its conversation',
        (WidgetTester tester) async {
      await _pumpApp(tester);
      String? opened;
      PushNotificationService.onOpenConversation =
          (String id, String? messageId) => opened = id;
      PushNotificationService.showForegroundMessage(
        _message(conversationId: 'c-123'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Hello from the test group'));
      await tester.pump();
      expect(opened, 'c-123');
      // The banner dismisses on tap.
      expect(find.text('Demo'), findsNothing);
    });

    testWidgets('tapping a banner without a conversation id just dismisses',
        (WidgetTester tester) async {
      await _pumpApp(tester);
      String? opened;
      PushNotificationService.onOpenConversation =
          (String id, String? messageId) => opened = id;
      PushNotificationService.showForegroundMessage(_message());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Hello from the test group'));
      await tester.pump();
      expect(opened, isNull);
      expect(find.text('Demo'), findsNothing);
    });

    testWidgets('banner auto-dismisses after 5 seconds',
        (WidgetTester tester) async {
      await _pumpApp(tester);
      PushNotificationService.showForegroundMessage(
        _message(conversationId: 'c-other'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Demo'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.text('Demo'), findsNothing);
    });

    testWidgets('a push with no title and no body shows nothing',
        (WidgetTester tester) async {
      await _pumpApp(tester);
      PushNotificationService.showForegroundMessage(
        const RemoteMessage(data: <String, dynamic>{}),
      );
      await tester.pump();
      expect(find.byType(ForegroundPushBanner), findsNothing);
    });
  });

  group('suppression for the open conversation (BUG E)', () {
    testWidgets('no banner when the push is for the open conversation',
        (WidgetTester tester) async {
      await _pumpApp(tester);
      PushNotificationService.setOpenConversation('c-1');
      PushNotificationService.showForegroundMessage(
        _message(conversationId: 'c-1'),
      );
      await tester.pump();
      expect(find.byType(ForegroundPushBanner), findsNothing);
    });

    testWidgets('banner shows for a different conversation',
        (WidgetTester tester) async {
      await _pumpApp(tester);
      PushNotificationService.setOpenConversation('c-1');
      PushNotificationService.showForegroundMessage(
        _message(conversationId: 'c-2'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ForegroundPushBanner), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
    });

    testWidgets('banner shows again after the conversation is closed',
        (WidgetTester tester) async {
      await _pumpApp(tester);
      PushNotificationService.setOpenConversation('c-1');
      PushNotificationService.clearOpenConversation('c-1');
      PushNotificationService.showForegroundMessage(
        _message(conversationId: 'c-1'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ForegroundPushBanner), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
    });

    testWidgets('clearing with a different id leaves the open chat set',
        (WidgetTester tester) async {
      await _pumpApp(tester);
      PushNotificationService.setOpenConversation('c-1');
      // Clearing for another conversation must not un-suppress c-1.
      PushNotificationService.clearOpenConversation('c-2');
      PushNotificationService.showForegroundMessage(
        _message(conversationId: 'c-1'),
      );
      await tester.pump();
      expect(find.byType(ForegroundPushBanner), findsNothing);
    });
  });

  group('banner size — small top strip (fix round 2, item 3)', () {
    testWidgets('banner fits in a small top strip, never full screen',
        (WidgetTester tester) async {
      await _pumpApp(tester);
      PushNotificationService.showForegroundMessage(
        _message(
          conversationId: 'c-other',
          body: 'A longer body that wraps onto a second line in the banner',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ForegroundPushBanner), findsOneWidget);

      // The overlay theater lays out a bare entry child with TIGHT
      // full-screen constraints, so before the fix the banner filled
      // the whole screen. Now it must be a small strip at the top:
      // at most a quarter of the screen height, top-anchored, with
      // side margins (narrower than the screen, but nearly as wide).
      // Measured on the visible card (the banner's Material): the
      // banner widget's own box is full-width by layout (its SafeArea
      // + Padding pass the width through), while the card — the
      // visible, tappable surface — carries the 12 px side margins.
      final Finder card = find.descendant(
        of: find.byType(ForegroundPushBanner),
        matching: find.byType(Material),
      );
      expect(card, findsOneWidget);
      final Size screen = tester.getSize(find.byType(MaterialApp));
      final Size cardSize = tester.getSize(card);
      final Offset topLeft = tester.getTopLeft(card);
      expect(
        cardSize.height,
        lessThanOrEqualTo(screen.height * 0.25),
        reason: 'banner height ${cardSize.height} exceeds a quarter '
            'of the screen height ${screen.height}',
      );
      expect(topLeft.dy, lessThan(48));
      expect(cardSize.width, lessThan(screen.width));
      expect(cardSize.width, greaterThan(screen.width * 0.8));

      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
    });
  });
}
