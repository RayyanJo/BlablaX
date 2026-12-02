import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/data/models/message.dart';

void main() {
  group('Message.fromJson — Phase 1 batch A fields', () {
    test('parses reactions, editedAt and replyTo', () {
      final Message message = Message.fromJson(<String, dynamic>{
        'id': 'm1',
        'conversationId': 'c1',
        'senderId': 'u1',
        'type': 'text',
        'content': 'hello',
        'createdAt': '2026-12-02T10:00:00.000Z',
        'reactions': <Map<String, dynamic>>[
          <String, dynamic>{
            'emoji': '❤️',
            'count': 2,
            'userIds': <String>['u1', 'u2'],
            'reactedByMe': true,
          },
          <String, dynamic>{
            'emoji': '👍',
            'count': 1,
            'userIds': <String>['u2'],
            'reactedByMe': false,
          },
        ],
        'editedAt': '2026-12-02T10:05:00.000Z',
        'replyTo': <String, dynamic>{
          'id': 'm0',
          'senderId': 'u2',
          'content': 'original',
        },
      });
      expect(message.reactions.length, 2);
      expect(message.reactions.first.emoji, '❤️');
      expect(message.reactions.first.count, 2);
      expect(message.reactions.first.userIds, <String>['u1', 'u2']);
      expect(message.reactions.first.reactedByMe, isTrue);
      expect(message.reactions.last.reactedByMe, isFalse);
      expect(message.editedAt, isNotNull);
      expect(message.replyTo, isNotNull);
      expect(message.replyTo!.id, 'm0');
      expect(message.replyTo!.senderId, 'u2');
      expect(message.replyTo!.content, 'original');
      expect(message.replyToId, 'm0');
    });

    test('defaults to no reactions / no edit / no quote', () {
      final Message message = Message.fromJson(<String, dynamic>{
        'id': 'm1',
        'conversationId': 'c1',
        'senderId': 'u1',
        'type': 'text',
        'content': 'hello',
        'createdAt': '2026-12-02T10:00:00.000Z',
      });
      expect(message.reactions, isEmpty);
      expect(message.editedAt, isNull);
      // A deleted original arrives as replyTo: null — no quote is rendered.
      expect(message.replyTo, isNull);
      expect(message.replyToId, isNull);
    });

    test('round-trips reactions, editedAt and replyTo through toJson', () {
      final Message message = Message.fromJson(<String, dynamic>{
        'id': 'm1',
        'conversationId': 'c1',
        'senderId': 'u1',
        'type': 'text',
        'content': 'hello',
        'createdAt': '2026-12-02T10:00:00.000Z',
        'reactions': <Map<String, dynamic>>[
          <String, dynamic>{
            'emoji': '😂',
            'count': 1,
            'userIds': <String>['u2'],
            'reactedByMe': false,
          },
        ],
        'editedAt': '2026-12-02T10:05:00.000Z',
        'replyTo': <String, dynamic>{
          'id': 'm0',
          'senderId': 'u2',
          'content': 'original',
        },
      });
      final Message reparsed = Message.fromJson(message.toJson());
      expect(reparsed.reactions.length, 1);
      expect(reparsed.reactions.first.emoji, '😂');
      expect(reparsed.editedAt, isNotNull);
      expect(reparsed.replyTo?.content, 'original');
    });

    test('copyWith replaces reactions and editedAt', () {
      final Message message = Message.fromJson(<String, dynamic>{
        'id': 'm1',
        'conversationId': 'c1',
        'senderId': 'u1',
        'type': 'text',
        'content': 'hello',
        'createdAt': '2026-12-02T10:00:00.000Z',
      });
      final DateTime editedAt = DateTime.utc(2026, 12, 2, 10, 5);
      final Message updated = message.copyWith(
        text: 'hello!',
        editedAt: editedAt,
        reactions: const <MessageReaction>[
          MessageReaction(
            emoji: '👍',
            count: 1,
            userIds: <String>['u1'],
            reactedByMe: true,
          ),
        ],
      );
      expect(updated.text, 'hello!');
      expect(updated.editedAt, editedAt);
      expect(updated.reactions.first.emoji, '👍');
    });
  });

  group('toggleReactionInList', () {
    test('adds a new reaction for the user', () {
      final List<MessageReaction> updated =
          toggleReactionInList(<MessageReaction>[], '❤️', 'u1');
      expect(updated.length, 1);
      expect(updated.first.count, 1);
      expect(updated.first.reactedByMe, isTrue);
    });

    test('removes the reaction when the user already reacted', () {
      const List<MessageReaction> current = <MessageReaction>[
        MessageReaction(
          emoji: '❤️',
          count: 1,
          userIds: <String>['u1'],
          reactedByMe: true,
        ),
      ];
      expect(toggleReactionInList(current, '❤️', 'u1'), isEmpty);
    });

    test('removes only the user from a shared reaction', () {
      const List<MessageReaction> current = <MessageReaction>[
        MessageReaction(
          emoji: '❤️',
          count: 2,
          userIds: <String>['u1', 'u2'],
          reactedByMe: true,
        ),
      ];
      final List<MessageReaction> updated =
          toggleReactionInList(current, '❤️', 'u1');
      expect(updated.length, 1);
      expect(updated.first.count, 1);
      expect(updated.first.userIds, <String>['u2']);
      expect(updated.first.reactedByMe, isFalse);
    });

    test('adds the user to an existing reaction by someone else', () {
      const List<MessageReaction> current = <MessageReaction>[
        MessageReaction(
          emoji: '👍',
          count: 1,
          userIds: <String>['u2'],
          reactedByMe: false,
        ),
      ];
      final List<MessageReaction> updated =
          toggleReactionInList(current, '👍', 'u1');
      expect(updated.first.count, 2);
      expect(updated.first.userIds, <String>['u2', 'u1']);
      expect(updated.first.reactedByMe, isTrue);
    });
  });

  group('Conversation disappearing timer', () {
    test('parses disappearingSeconds and copyWithDisappearing clears it', () {
      final Conversation conversation =
          Conversation.fromJson(<String, dynamic>{
        'id': 'c1',
        'title': 'Chat',
        'type': 'dm',
        'createdAt': '2026-12-02T10:00:00.000Z',
        'participants': <Map<String, dynamic>>[
          <String, dynamic>{'userId': 'u1'},
        ],
        'disappearingSeconds': 86400,
      });
      expect(conversation.disappearingSeconds, 86400);
      expect(
        conversation.copyWithDisappearing(null).disappearingSeconds,
        isNull,
      );
      expect(
        conversation.copyWithDisappearing(604800).disappearingSeconds,
        604800,
      );
    });
  });

  group('UserPresence', () {
    test('parses online + lastSeenAt', () {
      final UserPresence presence = UserPresence.fromJson(<String, dynamic>{
        'userId': 'u2',
        'online': false,
        'lastSeenAt': '2026-12-02T09:30:00.000Z',
      });
      expect(presence.userId, 'u2');
      expect(presence.online, isFalse);
      expect(presence.lastSeenAt, isNotNull);
    });

    test('parses an online user with no lastSeenAt', () {
      final UserPresence presence = UserPresence.fromJson(<String, dynamic>{
        'userId': 'u2',
        'online': true,
      });
      expect(presence.online, isTrue);
      expect(presence.lastSeenAt, isNull);
    });
  });
}
