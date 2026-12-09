import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/data/models/message.dart';

Map<String, dynamic> _json({
  List<Map<String, dynamic>>? citations,
  bool includeCitations = true,
}) {
  return <String, dynamic>{
    'id': 'm1',
    'conversationId': 'c1',
    'senderId': 'u-ai',
    'type': 'text',
    'content': 'The restaurant is on Friday.',
    'createdAt': '2026-12-09T10:00:00.000Z',
    'isAiReply': true,
    if (includeCitations) 'citations': citations,
  };
}

void main() {
  group('Message citations (fix round, item 16)', () {
    test('parses citations with messageId + content', () {
      final Message message = Message.fromJson(
        _json(
          citations: <Map<String, dynamic>>[
            <String, dynamic>{
              'messageId': 'm-source',
              'content': 'قررنا نروح عالمطعم يوم الجمعة',
            },
          ],
        ),
      );
      expect(message.citations.length, 1);
      expect(message.citations.first.messageId, 'm-source');
      expect(
        message.citations.first.content,
        'قررنا نروح عالمطعم يوم الجمعة',
      );
    });

    test('accepts the memory-ask snippet shape too', () {
      final Message message = Message.fromJson(
        _json(
          citations: <Map<String, dynamic>>[
            <String, dynamic>{
              'messageId': 'm-source',
              'snippet': 'Monday at 5',
            },
          ],
        ),
      );
      expect(message.citations.first.content, 'Monday at 5');
    });

    test('absent citations read as none — no crash, nothing rendered', () {
      final Message message = Message.fromJson(_json(includeCitations: false));
      expect(message.citations, isEmpty);
    });

    test('entries without a message id are dropped', () {
      final Message message = Message.fromJson(
        _json(
          citations: <Map<String, dynamic>>[
            <String, dynamic>{'content': 'no id here'},
            <String, dynamic>{'messageId': 'm-ok', 'content': 'kept'},
          ],
        ),
      );
      expect(message.citations.length, 1);
      expect(message.citations.first.messageId, 'm-ok');
    });

    test('copyWith preserves citations; toJson round-trips them', () {
      final Message message = Message.fromJson(
        _json(
          citations: <Map<String, dynamic>>[
            <String, dynamic>{'messageId': 'm1', 'content': 'src'},
          ],
        ),
      );
      final Message copied = message.copyWith(text: 'edited');
      expect(copied.citations.length, 1);
      final Map<String, dynamic> json = message.toJson();
      final List<dynamic> roundTripped =
          json['citations'] as List<dynamic>;
      expect(roundTripped.length, 1);
      expect(
        (roundTripped.first as Map<String, dynamic>)['messageId'],
        'm1',
      );
    });
  });

  group('Message.localOnly (fix round, item 17)', () {
    test('defaults to false and is never serialised to the server', () {
      final Message message = Message.fromJson(_json(includeCitations: false));
      expect(message.localOnly, isFalse);
      expect(message.toJson().containsKey('localOnly'), isFalse);
      final Message local = message.copyWith(localOnly: true);
      expect(local.localOnly, isTrue);
      expect(local.toJson().containsKey('localOnly'), isFalse);
    });
  });
}
