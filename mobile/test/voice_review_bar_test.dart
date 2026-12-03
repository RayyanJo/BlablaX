import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/presentation/screens/chat_screen.dart';

/// The review bar replaces the composer for a finished recording: the
/// user listens, then explicitly sends or deletes. These tests cover
/// the wiring (callbacks + playing flag) without touching a real
/// microphone — playback of a missing file fails gracefully inside
/// VoiceNoteBubble, which is the behaviour under test here too.

Widget _harness({
  required bool isPlaying,
  required VoidCallback onPlay,
  required VoidCallback onSend,
  required VoidCallback onDelete,
}) {
  return MaterialApp(
    home: Scaffold(
      body: VoiceReviewBar(
        audioPath: '/tmp/nonexistent-voice.m4a',
        durationSeconds: 7,
        isPlaying: isPlaying,
        onPlay: onPlay,
        onSend: onSend,
        onDelete: onDelete,
      ),
    ),
  );
}

void main() {
  testWidgets('review bar shows the duration and fires send / delete',
      (WidgetTester tester) async {
    bool sent = false;
    bool deleted = false;
    await tester.pumpWidget(_harness(
      isPlaying: false,
      onPlay: () {},
      onSend: () => sent = true,
      onDelete: () => deleted = true,
    ));
    await tester.pump();

    expect(find.text('0:07'), findsOneWidget);
    await tester.tap(find.byTooltip('Send voice note'));
    await tester.pump();
    expect(sent, isTrue);
    await tester.tap(find.byTooltip('Delete voice note'));
    await tester.pump();
    expect(deleted, isTrue);
  });

  testWidgets('tapping play flips the playing flag to pause',
      (WidgetTester tester) async {
    bool playing = false;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return Scaffold(
              body: VoiceReviewBar(
                audioPath: '/tmp/nonexistent-voice.m4a',
                durationSeconds: 7,
                isPlaying: playing,
                onPlay: () => setState(() => playing = !playing),
                onSend: () {},
                onDelete: () {},
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();

    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    await tester.tap(find.byTooltip('Play voice note'));
    await tester.pump();
    expect(playing, isTrue);
    expect(find.byIcon(Icons.pause), findsOneWidget);
  });
}
