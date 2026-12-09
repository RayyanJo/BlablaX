// Regression tests for the fix-round foreground gate (2026-12-09):
// no in-app sound may play unless the app is in the foreground
// (AppLifecycleState.resumed). The gate lives once in
// AppSoundService._play, so every sound is covered: send swoosh,
// received ding, key click, dolphin whoosh.
//
// The lifecycle check is injectable (AppSoundService constructor),
// so these are plain unit tests — no widget binding lifecycle
// juggling. One widget test at the end checks the default (real
// binding) path.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/settings/data/sound_service.dart';

class _RecordingPlayer implements SoundPlayer {
  final List<String> played = <String>[];

  @override
  Future<void> play(String asset) async {
    played.add(asset);
  }
}

AppSoundService _service(
  _RecordingPlayer player,
  AppLifecycleState state,
) =>
    AppSoundService(
      player: player,
      isEnabled: () => true,
      lifecycleState: () => state,
    );

void main() {
  group('AppSoundService foreground gate', () {
    test('plays every sound while resumed', () async {
      final _RecordingPlayer player = _RecordingPlayer();
      final AppSoundService sounds = _service(player, AppLifecycleState.resumed);
      await sounds.playSend();
      await sounds.playReceived();
      await sounds.playDolphin();
      await sounds.playKeyClick();
      expect(player.played, <String>[
        AppSoundService.sendAsset,
        AppSoundService.receivedAsset,
        AppSoundService.dolphinAsset,
        AppSoundService.keyClickAsset,
      ]);
    });

    test('plays nothing while paused (backgrounded)', () async {
      final _RecordingPlayer player = _RecordingPlayer();
      final AppSoundService sounds = _service(player, AppLifecycleState.paused);
      await sounds.playSend();
      await sounds.playReceived();
      await sounds.playDolphin();
      await sounds.playKeyClick();
      expect(player.played, isEmpty);
    });

    test('plays nothing while hidden', () async {
      final _RecordingPlayer player = _RecordingPlayer();
      final AppSoundService sounds = _service(player, AppLifecycleState.hidden);
      await sounds.playSend();
      await sounds.playReceived();
      expect(player.played, isEmpty);
    });

    test('plays nothing while inactive', () async {
      final _RecordingPlayer player = _RecordingPlayer();
      final AppSoundService sounds = _service(player, AppLifecycleState.inactive);
      await sounds.playSend();
      await sounds.playReceived();
      expect(player.played, isEmpty);
    });

    test('plays nothing while detached', () async {
      final _RecordingPlayer player = _RecordingPlayer();
      final AppSoundService sounds = _service(player, AppLifecycleState.detached);
      await sounds.playSend();
      await sounds.playReceived();
      expect(player.played, isEmpty);
    });

    test('a late send confirm after backgrounding stays silent', () async {
      // The reported bug: the send swoosh fired on server confirm,
      // which can arrive after the user backgrounded the app.
      final _RecordingPlayer player = _RecordingPlayer();
      final AppSoundService sounds = _service(player, AppLifecycleState.resumed);
      await sounds.playSend();
      expect(player.played, <String>[AppSoundService.sendAsset]);

      // App backgrounds; a second (late) confirm must not swoosh.
      final AppSoundService backgrounded =
          _service(player, AppLifecycleState.paused);
      await backgrounded.playSend();
      expect(player.played, <String>[AppSoundService.sendAsset]);
    });

    test('the toggle still wins when resumed', () async {
      final _RecordingPlayer player = _RecordingPlayer();
      final AppSoundService sounds = AppSoundService(
        player: player,
        isEnabled: () => false,
        lifecycleState: () => AppLifecycleState.resumed,
      );
      await sounds.playSend();
      await sounds.playReceived();
      expect(player.played, isEmpty);
    });
  });

  testWidgets('default lifecycle (real binding, resumed) plays sounds',
      (WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
    final _RecordingPlayer player = _RecordingPlayer();
    final AppSoundService sounds = AppSoundService(
      player: player,
      isEnabled: () => true,
    );
    await sounds.playSend();
    expect(player.played, <String>[AppSoundService.sendAsset]);

    // Same service, app backgrounded: the gate must now suppress.
    tester.binding.handleAppLifecycleStateChanged(
      AppLifecycleState.paused,
    );
    await sounds.playReceived();
    expect(player.played, <String>[AppSoundService.sendAsset]);
  });
}
