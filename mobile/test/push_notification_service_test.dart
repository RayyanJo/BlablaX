import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/notifications/push_notification_service.dart';

void main() {
  test('register-device payload matches the backend RegisterDeviceDto',
      () {
    final payload = buildRegisterDevicePayload(
      deviceId: 'device-123',
      pushToken: 'fcm-token-abc',
    );
    expect(payload, <String, String>{
      'device_id': 'device-123',
      'platform': 'android',
      'push_token': 'fcm-token-abc',
      'provider': 'fcm',
    });
  });

  group('pushConversationId', () {
    test('reads the conversationId from the push data payload', () {
      expect(
        pushConversationId(<String, dynamic>{
          'conversationId': 'c-123',
          'messageId': 'm-1',
          'type': 'message',
        }),
        'c-123',
      );
    });

    test('returns null when the payload carries no conversation id', () {
      expect(pushConversationId(<String, dynamic>{}), isNull);
      expect(
        pushConversationId(<String, dynamic>{'conversationId': ''}),
        isNull,
      );
      expect(
        pushConversationId(<String, dynamic>{'conversationId': 42}),
        isNull,
      );
    });
  });

  group('shouldSuppressForegroundPush (BUG E)', () {
    test('suppresses a push for the conversation open on screen', () {
      expect(
        shouldSuppressForegroundPush(
          conversationId: 'c-1',
          openConversationId: 'c-1',
        ),
        isTrue,
      );
    });

    test('does not suppress a push for another conversation', () {
      expect(
        shouldSuppressForegroundPush(
          conversationId: 'c-2',
          openConversationId: 'c-1',
        ),
        isFalse,
      );
    });

    test('does not suppress when no conversation is open', () {
      expect(
        shouldSuppressForegroundPush(
          conversationId: 'c-1',
          openConversationId: null,
        ),
        isFalse,
      );
    });

    test('never suppresses a push with no conversation id', () {
      expect(
        shouldSuppressForegroundPush(
          conversationId: null,
          openConversationId: 'c-1',
        ),
        isFalse,
      );
    });
  });
}
