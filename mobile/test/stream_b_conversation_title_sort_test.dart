import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/ai/data/transcription_service.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/chat/presentation/screens/chat_screen.dart';
import 'package:blablax/features/chat/presentation/widgets/voice_note_bubble.dart';

Conversation _conversation({
  required String id,
  String title = '',
  bool isGroup = false,
  DateTime? updatedAt,
  List<String> participantIds = const <String>['me', 'other'],
}) {
  return Conversation(
    id: id,
    title: title,
    isGroup: isGroup,
    updatedAt: updatedAt ?? DateTime(2026, 12, 9, 10),
    participantIds: participantIds,
  );
}

void main() {
  group('sortConversationsForList (fix round, item 7)', () {
    test('newest conversation first, by last-message time desc', () {
      final List<Conversation> sorted = sortConversationsForList(
        <Conversation>[
          _conversation(
            id: 'old',
            updatedAt: DateTime(2026, 12, 9, 9),
          ),
          _conversation(
            id: 'new',
            updatedAt: DateTime(2026, 12, 9, 12),
          ),
          _conversation(
            id: 'mid',
            updatedAt: DateTime(2026, 12, 9, 10),
          ),
        ],
      );
      expect(
        sorted.map((Conversation c) => c.id).toList(),
        <String>['new', 'mid', 'old'],
      );
    });

    test('a new incoming message bumps its conversation to the top', () {
      final List<Conversation> before = sortConversationsForList(
        <Conversation>[
          _conversation(id: 'a', updatedAt: DateTime(2026, 12, 9, 12)),
          _conversation(id: 'b', updatedAt: DateTime(2026, 12, 9, 11)),
        ],
      );
      expect(before.first.id, 'a');
      // Simulate updateLastMessage: 'b' gets a newer updatedAt.
      final List<Conversation> after = sortConversationsForList(
        before
            .map(
              (Conversation c) => c.id == 'b'
                  ? c.copyWith(updatedAt: DateTime(2026, 12, 9, 13))
                  : c,
            )
            .toList(),
      );
      expect(after.first.id, 'b');
    });

    test('pinned conversations sort above the rest, newest first', () {
      final List<Conversation> sorted = sortConversationsForList(
        <Conversation>[
          _conversation(id: 'new', updatedAt: DateTime(2026, 12, 9, 12)),
          _conversation(id: 'pinned-old', updatedAt: DateTime(2026, 12, 9, 8)),
          _conversation(id: 'pinned-new', updatedAt: DateTime(2026, 12, 9, 9)),
        ],
        pinnedIds: <String>{'pinned-old', 'pinned-new'},
      );
      expect(
        sorted.map((Conversation c) => c.id).toList(),
        <String>['pinned-new', 'pinned-old', 'new'],
      );
    });
  });

  group('Conversation.otherParticipantId + title fallback (item 6)', () {
    test('DM returns the other participant id', () {
      final Conversation dm = _conversation(id: 'dm');
      expect(dm.otherParticipantId('me'), 'other');
      expect(dm.otherParticipantId('other'), 'me');
    });

    test('group returns null; DM with no other participant returns null',
        () {
      final Conversation group = _conversation(
        id: 'g',
        isGroup: true,
        participantIds: <String>['me', 'a', 'b'],
      );
      expect(group.otherParticipantId('me'), isNull);
      final Conversation solo = _conversation(
        id: 'solo',
        participantIds: <String>['me'],
      );
      expect(solo.otherParticipantId('me'), isNull);
    });

    test('backend DM payload carries no title (the bug shape)', () {
      final Conversation dm = Conversation.fromJson(<String, dynamic>{
        'id': 'dm-1',
        'type': 'dm',
        'participants': <Map<String, dynamic>>[
          <String, dynamic>{'userId': 'me', 'role': 'owner'},
          <String, dynamic>{'userId': 'u-muse', 'role': 'member'},
        ],
        'createdAt': '2026-12-09T10:00:00.000Z',
      });
      expect(dm.title, isEmpty);
      expect(dm.otherParticipantId('me'), 'u-muse');
    });
  });

  group('extractPrivateAiPrompt (fix round, item 17)', () {
    test('removes the @AI mention and returns the question', () {
      expect(
        extractPrivateAiPrompt('@AI متى الاجتماع؟'),
        'متى الاجتماع؟',
      );
      expect(
        extractPrivateAiPrompt('hello @AI what time is the meeting?'),
        'hello what time is the meeting?',
      );
    });

    test('returns null without a mention or with an empty prompt', () {
      expect(extractPrivateAiPrompt('hello there'), isNull);
      expect(extractPrivateAiPrompt('@AI'), isNull);
      expect(extractPrivateAiPrompt('@AI   '), isNull);
    });

    test('does not match an email address or a word containing ai', () {
      expect(extractPrivateAiPrompt('mail me at a@ai.com'), isNull);
      expect(extractPrivateAiPrompt('said the mail arrived'), isNull);
    });
  });

  group('PrivateAiAnswer.fromJson (item 17 contract)', () {
    test('parses reply + citations', () {
      final PrivateAiAnswer answer =
          PrivateAiAnswer.fromJson(<String, dynamic>{
        'reply': 'Friday.',
        'citations': <Map<String, dynamic>>[
          <String, dynamic>{
            'messageId': 'm1',
            'content': 'قررنا نروح عالمطعم يوم الجمعة',
          },
        ],
      });
      expect(answer.reply, 'Friday.');
      expect(answer.citations.length, 1);
      expect(answer.citations.first.messageId, 'm1');
      expect(answer.citations.first.content, 'قررنا نروح عالمطعم يوم الجمعة');
    });

    test('missing reply reads empty; missing citations read none', () {
      final PrivateAiAnswer answer =
          PrivateAiAnswer.fromJson(<String, dynamic>{});
      expect(answer.reply, isEmpty);
      expect(answer.citations, isEmpty);
    });
  });

  group('displayTranscriptText (fix round, item 18)', () {
    TranscriptionResult result({
      required String text,
      String? originalText,
      bool convertedToMsa = false,
    }) {
      return TranscriptionResult(
        text: text,
        originalText: originalText,
        convertedToMsa: convertedToMsa,
        requestedLocale: 'auto',
        model: 'whisper',
      );
    }

    test('verbatim transcript shows as-is', () {
      expect(
        displayTranscriptText(result(text: 'رحنا عالمطعم')),
        'رحنا عالمطعم',
      );
    });

    test('converted transcript leads with the verbatim original', () {
      expect(
        displayTranscriptText(
          result(
            text: 'ذهبنا إلى المطعم',
            originalText: 'رحنا عالمطعم',
            convertedToMsa: true,
          ),
        ),
        'رحنا عالمطعم',
      );
    });

    test('converted without an original falls back to the text', () {
      expect(
        displayTranscriptText(
          result(text: 'ذهبنا إلى المطعم', convertedToMsa: true),
        ),
        'ذهبنا إلى المطعم',
      );
    });
  });
}
