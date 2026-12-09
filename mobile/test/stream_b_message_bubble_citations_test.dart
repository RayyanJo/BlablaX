import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/widgets/message_bubble.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

Message _message({
  bool isAiReply = false,
  List<MessageCitation> citations = const <MessageCitation>[],
  bool localOnly = false,
  String text = 'The restaurant is on Friday.',
}) {
  return Message(
    id: 'm1',
    conversationId: 'c1',
    senderId: isAiReply ? 'ai@blablax.local' : 'u2',
    type: MessageType.text,
    text: text,
    createdAt: DateTime(2026, 12, 9, 10, 0),
    isAiReply: isAiReply,
    citations: citations,
    localOnly: localOnly,
  );
}

Future<void> _pumpBubble(
  WidgetTester tester,
  Message message, {
  ValueChanged<String>? onCitationTap,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: MessageBubble(
          message: message,
          isMine: false,
          onCitationTap: onCitationTap,
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('MessageBubble citations (fix round, item 16)', () {
    testWidgets('shows a Source chip per citation on an AI reply',
        (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(
          isAiReply: true,
          citations: const <MessageCitation>[
            MessageCitation(
              messageId: 'm-source',
              content: 'قررنا نروح عالمطعم يوم الجمعة',
            ),
          ],
        ),
      );
      expect(find.textContaining('Source'), findsOneWidget);
      expect(
        find.textContaining('قررنا نروح عالمطعم'),
        findsOneWidget,
      );
    });

    testWidgets('tapping a Source chip reports its message id',
        (WidgetTester tester) async {
      String? tappedId;
      await _pumpBubble(
        tester,
        _message(
          isAiReply: true,
          citations: const <MessageCitation>[
            MessageCitation(messageId: 'm-source', content: 'Friday'),
          ],
        ),
        onCitationTap: (String id) => tappedId = id,
      );
      await tester.tap(find.textContaining('Source'));
      await tester.pump();
      expect(tappedId, 'm-source');
    });

    testWidgets('no Source chip without citations',
        (WidgetTester tester) async {
      await _pumpBubble(tester, _message(isAiReply: true));
      expect(find.textContaining('Source'), findsNothing);
    });

    testWidgets('no Source chip on a human message, even with citations',
        (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(
          citations: const <MessageCitation>[
            MessageCitation(messageId: 'm-source', content: 'Friday'),
          ],
        ),
      );
      expect(find.textContaining('Source'), findsNothing);
    });
  });

  group('MessageBubble local-only marker (fix round, item 17)', () {
    testWidgets('marks a local-only bubble "Only you can see this"',
        (WidgetTester tester) async {
      await _pumpBubble(tester, _message(localOnly: true));
      expect(find.text('Only you can see this'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    });

    testWidgets('no marker on a normal message',
        (WidgetTester tester) async {
      await _pumpBubble(tester, _message());
      expect(find.text('Only you can see this'), findsNothing);
    });
  });
}
