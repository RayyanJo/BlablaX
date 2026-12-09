import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/widgets/message_bubble.dart';
import 'package:blablax/features/chat/presentation/widgets/voice_note_bubble.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

// Fix round 2, item 3: the SENT voice-note bubble (light-green box)
// must be visibly smaller than a received one — narrower and compact
// inside. The recording review bar (chat_screen.dart) is a different
// widget and is untouched by this change.

Message _voiceMessage({required bool isMine}) {
  return Message(
    id: isMine ? 'm-sent' : 'm-received',
    conversationId: 'c1',
    senderId: isMine ? 'me' : 'u2',
    type: MessageType.voice,
    durationSeconds: 12,
    createdAt: DateTime(2026, 12, 9, 10, 0),
  );
}

Future<void> _pumpBubble(
  WidgetTester tester,
  Message message, {
  required bool isMine,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: MessageBubble(message: message, isMine: isMine),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('sent voice-note bubble size (fix round 2, item 3)', () {
    testWidgets('a sent voice note is narrower than a received one',
        (WidgetTester tester) async {
      // Default test viewport is 800 px wide: sent clamps to 200 px,
      // received to 260 px (0.55 * 800, clamped).
      await _pumpBubble(tester, _voiceMessage(isMine: true), isMine: true);
      final double sentWidth =
          tester.getSize(find.byType(VoiceNoteBubble)).width;

      await _pumpBubble(
        tester,
        _voiceMessage(isMine: false),
        isMine: false,
      );
      final double receivedWidth =
          tester.getSize(find.byType(VoiceNoteBubble)).width;

      expect(sentWidth, lessThan(receivedWidth));
      expect(sentWidth, lessThanOrEqualTo(200));
      expect(receivedWidth, 260);
    });

    testWidgets('the sent bubble uses the compact layout',
        (WidgetTester tester) async {
      await _pumpBubble(tester, _voiceMessage(isMine: true), isMine: true);
      final VoiceNoteBubble sent =
          tester.widget<VoiceNoteBubble>(find.byType(VoiceNoteBubble));
      expect(sent.compact, isTrue);

      await _pumpBubble(
        tester,
        _voiceMessage(isMine: false),
        isMine: false,
      );
      final VoiceNoteBubble received =
          tester.widget<VoiceNoteBubble>(find.byType(VoiceNoteBubble));
      expect(received.compact, isFalse);
    });
  });
}
