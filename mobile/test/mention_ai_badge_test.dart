import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/widgets/message_bubble.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

Message _message({bool isAiReply = false, String text = 'The answer is 42.'}) {
  return Message(
    id: 'm1',
    conversationId: 'c1',
    senderId: isAiReply ? 'u-ai' : 'u2',
    type: MessageType.text,
    text: text,
    createdAt: DateTime(2026, 12, 9, 10, 0),
    isAiReply: isAiReply,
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
  testWidgets('shows the AI badge on an AI assistant reply', (WidgetTester tester) async {
    await _pumpBubble(tester, _message(isAiReply: true));
    expect(find.text('AI'), findsOneWidget);
    expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
    expect(find.text('The answer is 42.'), findsOneWidget);
  });

  testWidgets('shows no AI badge on a human message', (WidgetTester tester) async {
    await _pumpBubble(tester, _message(isAiReply: false));
    expect(find.text('AI'), findsNothing);
    expect(find.byIcon(Icons.auto_awesome), findsNothing);
  });

  test('Message.fromJson reads isAiReply, defaulting to false', () {
    final Message withFlag = Message.fromJson(<String, dynamic>{
      'id': 'm1',
      'conversationId': 'c1',
      'senderId': 'u-ai',
      'type': 'text',
      'content': 'hi',
      'createdAt': '2026-12-09T10:00:00.000Z',
      'isAiReply': true,
    });
    expect(withFlag.isAiReply, isTrue);
    final Message withoutFlag = Message.fromJson(<String, dynamic>{
      'id': 'm2',
      'conversationId': 'c1',
      'senderId': 'u2',
      'type': 'text',
      'content': 'hi',
      'createdAt': '2026-12-09T10:00:00.000Z',
    });
    expect(withoutFlag.isAiReply, isFalse);
  });
}
