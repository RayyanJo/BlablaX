import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/widgets/message_bubble.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

Message _message({
  List<MessageReaction> reactions = const <MessageReaction>[],
  DateTime? editedAt,
  QuotedMessage? replyTo,
  String text = 'hello',
}) {
  return Message(
    id: 'm1',
    conversationId: 'c1',
    senderId: 'u2',
    type: MessageType.text,
    text: text,
    createdAt: DateTime(2026, 12, 2, 10, 0),
    reactions: reactions,
    editedAt: editedAt,
    replyTo: replyTo,
  );
}

Future<void> _pumpBubble(
  WidgetTester tester,
  Message message, {
  Locale locale = const Locale('en'),
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      home: Scaffold(
        body: MessageBubble(message: message, isMine: false),
      ),
    ),
  );
  await tester.pump();
}

Finder _directionFinder(TextDirection direction) {
  return find.byWidgetPredicate(
    (Widget widget) =>
        widget is Directionality && widget.textDirection == direction,
  );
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

  group('per-message text direction (BUG B)', () {
    testWidgets('English message is LTR even in an Arabic-locale app',
        (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(text: 'Hello, how are you?'),
        locale: const Locale('ar'),
      );
      // Ambient is RTL; the bubble must add its own LTR direction.
      expect(_directionFinder(TextDirection.ltr), findsOneWidget);
    });

    testWidgets('Arabic message is RTL even in an English-locale app',
        (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(text: 'مرحبا، كيف حالك؟'),
        locale: const Locale('en'),
      );
      // Ambient is LTR; the bubble must add its own RTL direction.
      expect(_directionFinder(TextDirection.rtl), findsOneWidget);
    });

    testWidgets('English quote is LTR while the body keeps its direction',
        (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(
          text: 'hello',
          replyTo: const QuotedMessage(
            id: 'm0',
            senderId: 'u1',
            content: 'original text',
          ),
        ),
        locale: const Locale('ar'),
      );
      // One LTR Directionality for the body, one for the quote.
      expect(_directionFinder(TextDirection.ltr), findsNWidgets(2));
    });

    testWidgets('Arabic quote is RTL while an English body stays LTR',
        (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(
          text: 'hello',
          replyTo: const QuotedMessage(
            id: 'm0',
            senderId: 'u1',
            content: 'النص الأصلي',
          ),
        ),
        locale: const Locale('en'),
      );
      // One RTL Directionality for the quote; two LTR ones — the ambient
      // one from MaterialApp (en locale) plus the English body.
      expect(_directionFinder(TextDirection.rtl), findsOneWidget);
      expect(_directionFinder(TextDirection.ltr), findsNWidgets(2));
    });
  });
}
