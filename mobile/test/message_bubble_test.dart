import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/widgets/message_bubble.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

Message _message({
  List<MessageReaction> reactions = const <MessageReaction>[],
  DateTime? editedAt,
  QuotedMessage? replyTo,
}) {
  return Message(
    id: 'm1',
    conversationId: 'c1',
    senderId: 'u2',
    type: MessageType.text,
    text: 'hello',
    createdAt: DateTime(2026, 12, 2, 10, 0),
    reactions: reactions,
    editedAt: editedAt,
    replyTo: replyTo,
  );
}

Future<void> _pumpBubble(WidgetTester tester, Message message) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: MessageBubble(message: message, isMine: false),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('shows reaction chips with counts', (WidgetTester tester) async {
    await _pumpBubble(
      tester,
      _message(
        reactions: const <MessageReaction>[
          MessageReaction(
            emoji: '❤️',
            count: 2,
            userIds: <String>['u1', 'u2'],
            reactedByMe: true,
          ),
          MessageReaction(
            emoji: '👍',
            count: 1,
            userIds: <String>['u2'],
            reactedByMe: false,
          ),
        ],
      ),
    );
    expect(find.text('❤️'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('👍'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('tapping a reaction chip toggles it', (WidgetTester tester) async {
    String? toggled;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: MessageBubble(
            message: _message(
              reactions: const <MessageReaction>[
                MessageReaction(
                  emoji: '❤️',
                  count: 1,
                  userIds: <String>['u1'],
                  reactedByMe: true,
                ),
              ],
            ),
            isMine: false,
            onToggleReaction: (String emoji) => toggled = emoji,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('❤️'));
    expect(toggled, '❤️');
  });

  testWidgets('shows the quote above a reply', (WidgetTester tester) async {
    await _pumpBubble(
      tester,
      _message(
        replyTo: const QuotedMessage(
          id: 'm0',
          senderId: 'u1',
          content: 'original text',
        ),
      ),
    );
    expect(find.text('original text'), findsOneWidget);
    expect(find.text('hello'), findsOneWidget);
  });

  testWidgets('shows no quote when replyTo is null (original deleted)',
      (WidgetTester tester) async {
    await _pumpBubble(tester, _message());
    expect(find.text('hello'), findsOneWidget);
    // No quote box: only the message text is rendered.
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('shows the edited label when editedAt is set',
      (WidgetTester tester) async {
    await _pumpBubble(
      tester,
      _message(editedAt: DateTime(2026, 12, 2, 10, 5)),
    );
    expect(find.text('Edited'), findsOneWidget);
  });

  testWidgets('shows no edited label when never edited',
      (WidgetTester tester) async {
    await _pumpBubble(tester, _message());
    expect(find.text('Edited'), findsNothing);
  });
}
