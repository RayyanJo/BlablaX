import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/notifications/push_notification_service.dart';

void main() {
  setUp(PushNotificationService.resetForTest);
  tearDown(PushNotificationService.resetForTest);

  group('handleNotificationTap (background tap)', () {
    test('routes to the conversation from the payload', () {
      final List<(String, String?)> opened = <(String, String?)>[];
      PushNotificationService.onOpenConversation =
          (String id, String? messageId) => opened.add((id, messageId));

      PushNotificationService.handleNotificationTap(
        const RemoteMessage(
          data: <String, dynamic>{
            'conversationId': 'c-9',
            'messageId': 'm-1',
            'type': 'message',
          },
        ),
      );

      expect(opened, <(String, String?)>[('c-9', 'm-1')]);
    });

    test('tap without a message id still opens the chat', () {
      final List<(String, String?)> opened = <(String, String?)>[];
      PushNotificationService.onOpenConversation =
          (String id, String? messageId) => opened.add((id, messageId));

      PushNotificationService.handleNotificationTap(
        const RemoteMessage(
          data: <String, dynamic>{
            'conversationId': 'c-9',
            'type': 'message',
          },
        ),
      );

      expect(opened, <(String, String?)>[('c-9', null)]);
    });

    test('does nothing when the payload carries no conversation id', () {
      final List<(String, String?)> opened = <(String, String?)>[];
      PushNotificationService.onOpenConversation =
          (String id, String? messageId) => opened.add((id, messageId));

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
      final List<(String, String?)> opened = <(String, String?)>[];
      PushNotificationService.onOpenConversation =
          (String id, String? messageId) => opened.add((id, messageId));

      PushNotificationService.handleTerminatedLaunchMessage(
        const RemoteMessage(
          data: <String, dynamic>{
            'conversationId': 'c-5',
            'messageId': 'm-2',
          },
        ),
      );
      // The router is not attached yet: nothing navigates immediately.
      expect(opened, isEmpty);

      PushNotificationService.deliverPendingNotificationTap();
      expect(opened, <(String, String?)>[('c-5', 'm-2')]);

      // Consumed: a second deliver navigates nowhere.
      PushNotificationService.deliverPendingNotificationTap();
      expect(opened, <(String, String?)>[('c-5', 'm-2')]);
    });

    test('a tap with no conversation id stashes nothing', () {
      final List<(String, String?)> opened = <(String, String?)>[];
      PushNotificationService.onOpenConversation =
          (String id, String? messageId) => opened.add((id, messageId));

      PushNotificationService.handleTerminatedLaunchMessage(
        const RemoteMessage(data: <String, dynamic>{}),
      );
      PushNotificationService.handleTerminatedLaunchMessage(null);
      PushNotificationService.deliverPendingNotificationTap();

      expect(opened, isEmpty);
    });

    test('resetForTest clears a stashed tap', () {
      final List<(String, String?)> opened = <(String, String?)>[];
      PushNotificationService.onOpenConversation =
          (String id, String? messageId) => opened.add((id, messageId));
      PushNotificationService.handleTerminatedLaunchMessage(
        const RemoteMessage(
          data: <String, dynamic>{'conversationId': 'c-5'},
        ),
      );

      PushNotificationService.resetForTest();
      PushNotificationService.onOpenConversation =
          (String id, String? messageId) => opened.add((id, messageId));
      PushNotificationService.deliverPendingNotificationTap();

      expect(opened, isEmpty);
    });
  });
}
