import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/notifications/push_notification_service.dart';

void main() {
  setUp(PushNotificationService.resetForTest);
  tearDown(PushNotificationService.resetForTest);

  group('handleNotificationTap (background tap)', () {
    test('routes to the conversation from the payload', () {
      final List<String> opened = <String>[];
      PushNotificationService.onOpenConversation = opened.add;

      PushNotificationService.handleNotificationTap(
        const RemoteMessage(
          data: <String, dynamic>{
            'conversationId': 'c-9',
            'messageId': 'm-1',
            'type': 'message',
          },
        ),
      );

      expect(opened, <String>['c-9']);
    });

    test('does nothing when the payload carries no conversation id', () {
      final List<String> opened = <String>[];
      PushNotificationService.onOpenConversation = opened.add;

      PushNotificationService.handleNotificationTap(
        const RemoteMessage(data: <String, dynamic>{'type': 'message'}),
      );
      PushNotificationService.handleNotificationTap(
        const RemoteMessage(
          data: <String, dynamic>{'conversationId': ''},
        ),
      );

      expect(opened, isEmpty);
    });
  });

  group('terminated-launch tap (getInitialMessage)', () {
    test('stashes the tap and navigates only on deliver, exactly once',
        () {
      final List<String> opened = <String>[];
      PushNotificationService.onOpenConversation = opened.add;

      PushNotificationService.handleTerminatedLaunchMessage(
        const RemoteMessage(
          data: <String, dynamic>{'conversationId': 'c-5'},
        ),
      );
      // The router is not attached yet: nothing navigates immediately.
      expect(opened, isEmpty);

      PushNotificationService.deliverPendingNotificationTap();
      expect(opened, <String>['c-5']);

      // Consumed: a second deliver navigates nowhere.
      PushNotificationService.deliverPendingNotificationTap();
      expect(opened, <String>['c-5']);
    });

    test('a tap with no conversation id stashes nothing', () {
      final List<String> opened = <String>[];
      PushNotificationService.onOpenConversation = opened.add;

      PushNotificationService.handleTerminatedLaunchMessage(
        const RemoteMessage(data: <String, dynamic>{}),
      );
      PushNotificationService.handleTerminatedLaunchMessage(null);
      PushNotificationService.deliverPendingNotificationTap();

      expect(opened, isEmpty);
    });

    test('resetForTest clears a stashed tap', () {
      final List<String> opened = <String>[];
      PushNotificationService.onOpenConversation = opened.add;
      PushNotificationService.handleTerminatedLaunchMessage(
        const RemoteMessage(
          data: <String, dynamic>{'conversationId': 'c-5'},
        ),
      );

      PushNotificationService.resetForTest();
      PushNotificationService.onOpenConversation = opened.add;
      PushNotificationService.deliverPendingNotificationTap();

      expect(opened, isEmpty);
    });
  });
}
