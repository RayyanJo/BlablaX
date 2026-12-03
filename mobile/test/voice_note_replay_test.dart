import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/presentation/widgets/voice_note_bubble.dart';

/// Regression test for item 48: after a voice note finishes playing,
/// tapping play again did nothing.
///
/// Root cause: just_audio stays in `ProcessingState.completed` at the
/// end of the file, and `play()` from that state is a no-op until the
/// player is seeked back. The fix rewinds on completion (and
/// defensively before replay). This test drives the real
/// [VoiceNoteBubble] against mocked just_audio platform channels:
/// the fake platform records method calls and emits playback events,
/// so the test proves a `seek` to 0 happens and a second `play`
/// follows it — without any real audio.
///
/// Channel shapes come from just_audio 0.9.46 /
/// just_audio_platform_interface 4.6.0:
/// - `com.ryanheise.just_audio.methods`: `init` (returns the player
///   id in its arguments), `disposePlayer`.
/// - `com.ryanheise.just_audio.methods.<id>`: `load` (returns
///   `{'duration': microseconds}`), `play`, `pause`, `seek`.
/// - `com.ryanheise.just_audio.events.<id>`: playback events
///   (`processingState` index: idle 0, loading 1, buffering 2,
///   ready 3, completed 4).

class _FakeJustAudio {
  _FakeJustAudio(this.tester);

  final WidgetTester tester;
  final List<String> methods = <String>[];
  final List<int?> seekPositions = <int?>[];
  MockStreamHandlerEventSink? _eventSink;

  /// When true, the fake platform fails the `load` call (e.g. the
  /// audio file is gone) so the bubble's failure path can be tested.
  bool failLoad = false;

  /// True once the player has subscribed to the event channel (the
  /// sink is installed). Events emitted before this are dropped.
  bool get hasSink => _eventSink != null;

  Map<String, dynamic> _event(int processingState, int positionMicros) {
    return <String, dynamic>{
      'processingState': processingState,
      'updateTime': DateTime.now().millisecondsSinceEpoch,
      'updatePosition': positionMicros,
      'bufferedPosition': positionMicros,
      'duration': 7000000,
      'currentIndex': 0,
    };
  }

  void install() {
    // just_audio's play() activates an AudioSession first
    // (getConfiguration + setActive on
    // `com.ryanheise.audio_session`); without this mock the play
    // request never reaches the fake platform.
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
          _installPlayer(id);
          return null;
        }
        // disposePlayer / disposeAllPlayers: empty map parses fine.
        return <String, dynamic>{};
      },
    );
  }

  void _installPlayer(String id) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      MethodChannel('com.ryanheise.just_audio.methods.$id'),
      (MethodCall call) async {
        methods.add(call.method);
        switch (call.method) {
          case 'load':
            if (failLoad) {
              throw PlatformException(
                code: 'load_failed',
                message: 'audio file could not be loaded',
              );
            }
            // The event subscription exists by now
            // (subscribeToEvents runs before _load), so reporting
            // `ready` as soon as load is seen unblocks
            // setFilePath, which waits for a non-loading state.
            // A microtask keeps it after the load response.
            scheduleMicrotask(() => _eventSink?.success(_event(3, 0)));
            return <String, dynamic>{'duration': 7000000};
          case 'seek':
            seekPositions.add(
              (call.arguments as Map)['position'] as int?,
            );
            // A real platform reports `ready` again after a seek
            // (the player is no longer `completed`); without this
            // the mock leaves just_audio's event stuck on completed
            // and play() re-broadcasts it.
            scheduleMicrotask(
              () => _eventSink?.success(
                _event(3, (call.arguments as Map)['position'] as int? ?? 0),
              ),
            );
            return <String, dynamic>{};
          default:
            return <String, dynamic>{};
        }
      },
    );
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
      EventChannel('com.ryanheise.just_audio.events.$id'),
      _EventSinkHandler((MockStreamHandlerEventSink sink) {
        _eventSink = sink;
      }),
    );
    // The position stream never emits in this test; a no-op handler
    // keeps its listen call from hanging.
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
      EventChannel('com.ryanheise.just_audio.data.$id'),
      _EventSinkHandler((_) {}),
    );
  }

  /// Pushes a playback event to the Dart side.
  void emit(int processingState, int positionMicros) {
    _eventSink?.success(_event(processingState, positionMicros));
  }

  void uninstall() {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.ryanheise.audio_session'),
      null,
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.ryanheise.just_audio.methods'),
      null,
    );
  }
}

class _EventSinkHandler extends MockStreamHandler {
  _EventSinkHandler(this._onListen);

  final void Function(MockStreamHandlerEventSink sink) _onListen;

  @override
  void onListen(dynamic arguments, MockStreamHandlerEventSink events) {
    _onListen(events);
  }

  @override
  void onCancel(dynamic arguments) {}
}

/// Lets just_audio's async chains run: fake-async pumps alone stall
/// them (the event delivery and the `firstWhere` wait inside `_load`
/// only resolve in real time), so each pump is followed by a real
/// 100 ms delay and another pump to rebuild the widget.
Future<void> _flushAudio(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 50));
  await tester.runAsync(
    () async => await Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('playing a finished voice note again rewinds and plays (item 48)',
      (WidgetTester tester) async {
    final _FakeJustAudio fake = _FakeJustAudio(tester);
    fake.install();
    addTearDown(fake.uninstall);

    bool playing = false;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return Scaffold(
              body: VoiceNoteBubble(
                durationSeconds: 7,
                isPlaying: playing,
                onPlay: () => setState(() => playing = !playing),
                audioSource: '/tmp/fake-voice-note.m4a',
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();
    // The event subscription only exists once activation starts
    // (the first play triggers it — the constructor only activates
    // the idle platform). The fake platform reports `ready` from
    // inside its `load` handler, which unblocks setFilePath; the
    // play request then reaches the platform through the mocked
    // audio session. Pump until it lands (async chains flush on
    // pump, no manual event needed).
    await tester.tap(find.byTooltip('Play voice note'));
    for (int i = 0; i < 10 && !fake.methods.contains('play'); i++) {
      await _flushAudio(tester);
    }

    // First play: load + play reach the fake platform.
    expect(playing, isTrue);
    expect(fake.methods, contains('load'));
    expect(fake.methods, contains('play'));

    // The note finishes: the fake platform reports completed at the
    // end of the file.
    fake.emit(4, 7000000);
    for (int i = 0; i < 10 && playing; i++) {
      await _flushAudio(tester);
    }
    // The bubble told the parent playback finished (pause icon gone)
    // and rewound the player to the start.
    expect(playing, isFalse);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(
      fake.seekPositions,
      contains(0),
      reason: 'completion must rewind so replay is possible',
    );

    // Second play: the tap must reach the platform as a real play
    // (before the fix, play() from `completed` was a no-op and
    // nothing was recorded after the first play).
    final int playsBefore = fake.methods.where((m) => m == 'play').length;
    await tester.tap(find.byTooltip('Play voice note'));
    for (int i = 0;
        i < 10 && fake.methods.where((m) => m == 'play').length <= playsBefore;
        i++) {
      await _flushAudio(tester);
    }
    expect(playing, isTrue);
    expect(
      fake.methods.where((m) => m == 'play').length,
      greaterThan(playsBefore),
      reason: 'replay must issue a second play to the platform',
    );
    // And the replay was preceded by a rewind to 0.
    expect(fake.seekPositions, contains(0));

    // Dispose the bubble (cancels its position-stream subscription
    // and the player): just_audio's position stream runs a periodic
    // timer that the test framework flags if still pending at the
    // end of the test.
    await tester.pumpWidget(const SizedBox.shrink());
    // Advance past one position-timer tick (16 ms): the timer only
    // notices the disposed player and cancels itself on its next
    // tick, so without this it is still pending at test teardown.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets(
      'a failed first play shows an error and resets to play '
      '(item 57)', (WidgetTester tester) async {
    final _FakeJustAudio fake = _FakeJustAudio(tester);
    fake.failLoad = true;
    fake.install();
    addTearDown(fake.uninstall);

    bool playing = false;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return Scaffold(
              body: VoiceNoteBubble(
                durationSeconds: 7,
                isPlaying: playing,
                onPlay: () => setState(() => playing = !playing),
                audioSource: '/tmp/fake-voice-note.m4a',
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();

    // First press: the platform fails the load (the file is gone).
    await tester.tap(find.byTooltip('Play voice note'));
    for (int i = 0; i < 10 && playing; i++) {
      await _flushAudio(tester);
    }

    // Before the fix the parent stayed in "playing" (pause icon, no
    // sound, no progress) and the only way out was tapping "pause" on
    // silence. Now the failure resets the parent: the play icon is
    // back, the user can retry, and the error says the file is gone
    // (the fake path does not exist on disk, like a cache-cleared
    // recording on a real phone).
    expect(playing, isFalse);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.textContaining('not found'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
  });
}
