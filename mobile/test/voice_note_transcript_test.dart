import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/ai/data/transcription_service.dart';
import 'package:blablax/features/chat/presentation/widgets/voice_note_bubble.dart';

/// Low-confidence transcript warning (diagnosed 2026-12-09).
///
/// Whisper hallucinates on recordings that are mostly handling rumble
/// instead of speech. The backend flags those transcripts
/// (`lowConfidence`); the bubble still shows the text but must warn
/// that it may be wrong, instead of presenting invented words as what
/// was said. A confident transcript shows no warning.
///
/// The bubble owns a just_audio player, so the platform channels are
/// mocked minimally (init only — nothing is played in these tests).

void _installMinimalJustAudio(WidgetTester tester) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('com.ryanheise.audio_session'),
    (MethodCall call) async {
      if (call.method == 'setActive') return true;
      return null;
    },
  );
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('com.ryanheise.just_audio.methods'),
    (MethodCall call) async {
      if (call.method == 'init') {
        final String id = (call.arguments as Map)['id'] as String;
        tester.binding.defaultBinaryMessenger.setMockStreamHandler(
          EventChannel('com.ryanheise.just_audio.events.$id'),
          _SilentStreamHandler(),
        );
        tester.binding.defaultBinaryMessenger.setMockStreamHandler(
          EventChannel('com.ryanheise.just_audio.data.$id'),
          _SilentStreamHandler(),
        );
        return null;
      }
      return <String, dynamic>{};
    },
  );
}

class _SilentStreamHandler extends MockStreamHandler {
  @override
  void onListen(dynamic arguments, MockStreamHandlerEventSink events) {}

  @override
  void onCancel(dynamic arguments) {}
}

Future<void> _pumpBubble(
  WidgetTester tester, {
  required TranscriptionResult transcript,
}) async {
  _installMinimalJustAudio(tester);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: VoiceNoteBubble(
          durationSeconds: 5,
          isPlaying: false,
          onPlay: () {},
          audioSource: '/tmp/fake-voice-note.m4a',
          transcript: transcript,
        ),
      ),
    ),
  );
  await tester.pump();
}

const TranscriptionResult _confident = TranscriptionResult(
  text: 'مرحبا كيف حالك',
  convertedToMsa: false,
  requestedLocale: 'ar-JO',
  model: 'whisper-large-v3-turbo',
);

const TranscriptionResult _hallucinated = TranscriptionResult(
  text: 'إدار جميطال عطالة ماني بحق عرف',
  convertedToMsa: false,
  requestedLocale: 'ar-JO',
  model: 'whisper-large-v3-turbo',
  lowConfidence: true,
);

void main() {
  testWidgets('low-confidence transcript shows the text AND a warning',
      (WidgetTester tester) async {
    await _pumpBubble(tester, transcript: _hallucinated);

    // The text is never hidden — but it is not presented as fact.
    expect(find.text('إدار جميطال عطالة ماني بحق عرف'), findsOneWidget);
    expect(find.textContaining('Unclear recording'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
  });

  testWidgets('confident transcript shows no warning',
      (WidgetTester tester) async {
    await _pumpBubble(tester, transcript: _confident);

    expect(find.text('مرحبا كيف حالك'), findsOneWidget);
    expect(find.textContaining('Unclear recording'), findsNothing);
    expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
  });
}
