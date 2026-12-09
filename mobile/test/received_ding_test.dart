// Regression tests for the received-ding rule (fix round, 2026-12-09):
// the ding must never play when the signed-in user id is unknown —
// the old code treated "unknown user" as "someone else sent it" and
// dinged, which could sound for an own-message echo. The open-chat
// and own-message suppressions are kept and covered here too.
//
// Tests the pure predicate [shouldPlayReceivedDing] in
// realtime_chat.dart — no socket or container needed.

import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/presentation/providers/realtime_chat.dart';

void main() {
  group('shouldPlayReceivedDing', () {
    test('dings for another user in a non-open conversation', () {
      expect(
        shouldPlayReceivedDing(
          conversationId: 'conv-a',
          openConversationId: 'conv-b',
          currentUserId: 'me',
          senderId: 'other',
        ),
        isTrue,
      );
    });

    test('does NOT ding when the signed-in user id is unknown', () {
      expect(
        shouldPlayReceivedDing(
          conversationId: 'conv-a',
          openConversationId: 'conv-b',
          currentUserId: '',
          senderId: 'other',
        ),
        isFalse,
      );
    });

    test('does NOT ding when the user id is unknown even if the sender differs',
        () {
      // The old rule dinged here ("a message arriving at all means
      // someone else sent it"). With no known user id there is no
      // way to tell an own-message echo from a real incoming message,
      // so silence is the safe choice.
      expect(
        shouldPlayReceivedDing(
          conversationId: 'conv-a',
          openConversationId: null,
          currentUserId: '',
          senderId: 'someone-else',
        ),
        isFalse,
      );
    });

    test('does NOT ding for the user\'s own messages', () {
      expect(
        shouldPlayReceivedDing(
          conversationId: 'conv-a',
          openConversationId: 'conv-b',
          currentUserId: 'me',
          senderId: 'me',
        ),
        isFalse,
      );
    });

    test('does NOT ding when the conversation is open on screen', () {
      expect(
        shouldPlayReceivedDing(
          conversationId: 'conv-a',
          openConversationId: 'conv-a',
          currentUserId: 'me',
          senderId: 'other',
        ),
        isFalse,
      );
    });

    test('dings when no conversation is open', () {
      expect(
        shouldPlayReceivedDing(
          conversationId: 'conv-a',
          openConversationId: null,
          currentUserId: 'me',
          senderId: 'other',
        ),
        isTrue,
      );
    });
  });
}
