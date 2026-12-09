// Tests for the per-conversation notification grouping contract
// (fix round, 2026-12-09).
//
// The group key itself is a pure derivation from the push payload's
// conversationId — the payload already carries what grouping needs
// (`data: { conversationId, messageId, type: 'message' }`), and the
// tap destination is already wired from that same field. What is
// NOT done here, and why, is documented on [pushNotificationGroupKey]
// in push_notification_service.dart: the backend sends FCM
// `notification` messages with no Android config, so the OS displays
// them itself and the app cannot regroup them — real grouping needs
// the backend to send data-only messages (or Android config) plus a
// local-notifications display path. These tests lock the contract
// that follow-up must use, so the key cannot drift silently.

import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/notifications/push_notification_service.dart';

void main() {
  group('pushNotificationGroupKey', () {
    test('derives a stable per-conversation group key', () {
      expect(
        pushNotificationGroupKey('conv-123'),
        'blablax_chat_conv-123',
      );
    });

    test('different conversations get different group keys', () {
      expect(
        pushNotificationGroupKey('conv-a') !=
            pushNotificationGroupKey('conv-b'),
        isTrue,
      );
    });

    test('same conversation always maps to the same group key', () {
      expect(
        pushNotificationGroupKey('conv-123'),
        pushNotificationGroupKey('conv-123'),
      );
    });

    test('the payload the backend sends carries the conversation id '
        'grouping (and tap routing) is derived from', () {
      // Exact data shape from
      // backend/src/notifications/notifications.service.ts:
      // data = { conversationId, messageId, type: 'message' }.
      const Map<String, dynamic> data = <String, dynamic>{
        'conversationId': 'conv-123',
        'messageId': 'msg-456',
        'type': 'message',
      };
      expect(pushConversationId(data), 'conv-123');
      expect(pushMessageId(data), 'msg-456');
      expect(
        pushNotificationGroupKey(pushConversationId(data)!),
        'blablax_chat_conv-123',
      );
    });

    test('a push with no conversation id has no group key to derive', () {
      expect(pushConversationId(<String, dynamic>{}), isNull);
    });
  });
}
