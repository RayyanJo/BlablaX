import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/widgets/message_bubble.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// Regression tests for item 49: a voice-note bubble sometimes did
/// not draw at all (a large empty gap where the note should be),
/// reappearing only after scrolling up and back down.
///
/// The exact first-paint failure did not reproduce in widget tests —
/// every built voice bubble measured a real height — so the fix
/// hardens the two fragile spots in that widget area instead of
/// claiming a reproduced root cause:
/// 1. the voice content sized itself from intrinsic widths (a
///    min-sized Row with a Flexible progress bar), which can differ
///    for items built off-screen during a fast scroll — it now has a
///    fixed width, so it lays out identically on first paint;
/// 2. the server never stores a voice duration, so every bubble
///    printed the wrong "0:00" — an unknown duration now shows no
///    duration text until the real one is known after the first play.
///
/// These tests pin the observable behaviour: voice bubbles keep a
/// real size and a play button through fast scrolling, a live append
/// and a full list reload, and no "0:00" is ever shown for an
/// unknown duration.

Message _msg(String id, MessageType type, {String? text}) {
  return Message(
    id: id,
    conversationId: 'c1',
    senderId: 'u1',
    type: type,
    text: text,
    mediaUrl: type == MessageType.voice ? '/tmp/nonexistent.m4a' : null,
    durationSeconds: type == MessageType.voice ? 7 : null,
    createdAt: DateTime(2026, 12, 3, 16, 0)
        .add(Duration(minutes: int.parse(id.substring(1)))),
  );
}

List<Message> _base() => <Message>[
      _msg('m1', MessageType.text, text: 'hello 1'),
      _msg('m2', MessageType.voice),
      _msg('m3', MessageType.text, text: 'hello 3'),
      _msg('m4', MessageType.voice),
      _msg('m5', MessageType.text, text: 'hello 5'),
      _msg('m6', MessageType.voice),
      _msg('m7', MessageType.text, text: 'hello 7'),
      _msg('m8', MessageType.voice),
      _msg('m9', MessageType.text, text: 'hello 9'),
      _msg('m10', MessageType.voice),
      _msg('m11', MessageType.text, text: 'hello 11'),
      _msg('m12', MessageType.voice),
    ];

void main() {
  // just_audio's AudioPlayer() needs its method channel mocked, or
  // its async init throws an unhandled MissingPluginException.
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.ryanheise.just_audio.methods'),
      (MethodCall call) async => <String, dynamic>{},
    );
  });

  testWidgets(
      'voice bubbles keep a real size and play button through fast '
      'scroll, live append and reload', (WidgetTester tester) async {
    List<Message> messages = _base();
    final Map<String, GlobalKey> keys = <String, GlobalKey>{};

    Finder voiceBubble(String id) => find.byWidgetPredicate(
          (Widget w) => w is MessageBubble && w.message.id == id,
        );

    void expectBuiltVoiceBubblesVisible() {
      for (final Message m in messages.where(
        (Message m) => m.type == MessageType.voice,
      )) {
        final Finder bubble = voiceBubble(m.id);
        if (bubble.evaluate().isEmpty) continue; // off-screen: not built
        final Size size = tester.getSize(bubble);
        expect(
          size.height,
          greaterThan(50),
          reason: 'voice bubble ${m.id} must draw, not leave a gap',
        );
        expect(
          find.descendant(of: bubble, matching: find.byIcon(Icons.play_arrow)),
          findsOneWidget,
          reason: 'voice bubble ${m.id} must show its play button',
        );
      }
    }

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return Scaffold(
              body: ListView.builder(
                reverse: true,
                itemCount: messages.length,
                itemBuilder: (BuildContext context, int index) {
                  final Message message =
                      messages.reversed.toList()[index];
                  return MessageBubble(
                    key: keys.putIfAbsent(
                      message.id,
                      () => GlobalKey(),
                    ),
                    message: message,
                    isMine: true,
                  );
                },
              ),
              floatingActionButton: FloatingActionButton(
                onPressed: () => setState(() {
                  // Live append (socket) + full list replacement
                  // (reload) with fresh Message objects, same ids.
                  messages = <Message>[
                    ...messages.map(
                      (Message m) => Message(
                        id: m.id,
                        conversationId: m.conversationId,
                        senderId: m.senderId,
                        type: m.type,
                        text: m.text,
                        mediaUrl: m.mediaUrl,
                        durationSeconds: m.durationSeconds,
                        createdAt: m.createdAt,
                      ),
                    ),
                    _msg('m13', MessageType.text, text: 'live!'),
                  ];
                }),
                child: const Icon(Icons.add),
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expectBuiltVoiceBubblesVisible();

    await tester.fling(find.byType(ListView), const Offset(0, -800), 3000);
    await tester.pumpAndSettle();
    expectBuiltVoiceBubblesVisible();

    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expectBuiltVoiceBubblesVisible();

    await tester.fling(find.byType(ListView), const Offset(0, 800), 3000);
    await tester.pumpAndSettle();
    expectBuiltVoiceBubblesVisible();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('a voice note with unknown duration never shows "0:00"',
      (WidgetTester tester) async {
    final Message voice = Message(
      id: 'v1',
      conversationId: 'c1',
      senderId: 'u1',
      type: MessageType.voice,
      mediaUrl: '/tmp/nonexistent.m4a',
      durationSeconds: null, // what the server returns: no duration
      createdAt: DateTime(2026, 12, 3, 16, 13),
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: MessageBubble(message: voice, isMine: true),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('0:00'), findsNothing);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
  });
}
