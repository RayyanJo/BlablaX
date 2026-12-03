import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App sounds (polish round, item 54): short, quiet, bundled WAVs played
/// through `just_audio` (already a dependency for voice notes — no new
/// audio package). Sounds are best-effort and never crash the app: every
/// playback failure is swallowed, and when the toggle is off nothing is
/// even attempted.
///
/// Limitations, stated honestly:
/// - There is no simple cross-platform way to detect the hardware silent
///   switch with the current dependencies, so silent mode is NOT
///   detected. The sounds are short (<0.4 s) and played at low volume
///   (0.4) to stay unobtrusive; the Settings toggle is the off switch.
/// - The dolphin whoosh plays from the dolphin send path
///   ([AppSoundService.playDolphin]); the swim overlay itself lives in
///   another worker's files and has no sound hook, so no sound is wired
///   into the overlay directly.

const String _soundsEnabledPrefsKey = 'blablax_sounds_enabled';

/// Sounds on/off, watched by the Settings screen. Default ON; persisted
/// with SharedPreferences (loaded in `main.dart` before the first frame).
final soundEnabledProvider = StateProvider<bool>((ref) => true);

/// The live sound service. The player is injectable so widget/unit tests
/// can record plays without touching platform audio.
final soundServiceProvider = Provider<AppSoundService>((ref) {
  return AppSoundService(
    player: JustAudioSoundPlayer(),
    isEnabled: () => ref.read(soundEnabledProvider),
  );
});

Future<void> persistSoundEnabled(bool enabled) async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_soundsEnabledPrefsKey, enabled);
}

/// Load the saved sounds choice (`true` = on, the default when nothing
/// was saved yet).
Future<bool> loadSavedSoundEnabled() async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  return prefs.getBool(_soundsEnabledPrefsKey) ?? true;
}

/// Minimal playback surface so tests can substitute a fake.
abstract class SoundPlayer {
  Future<void> play(String asset);
}

/// `just_audio` player for one short asset at a time. A single player is
/// reused; `setAsset` + `play` is awaited and every failure is swallowed
/// by the caller — a missing asset or a dead audio session must never
/// surface as an app error.
class JustAudioSoundPlayer implements SoundPlayer {
  final AudioPlayer _player = AudioPlayer();

  @override
  Future<void> play(String asset) async {
    await _player.setVolume(0.4);
    await _player.setAsset(asset);
    await _player.play();
  }
}

class AppSoundService {
  AppSoundService({required SoundPlayer player, required bool Function() isEnabled})
      : _player = player,
        _isEnabled = isEnabled;

  final SoundPlayer _player;
  final bool Function() _isEnabled;

  /// Last key-click play: keystrokes are throttled so holding a key (or
  /// fast typing) does not stack overlapping clicks.
  DateTime _lastKeyClick = DateTime.fromMillisecondsSinceEpoch(0);

  static const Duration keyClickThrottle = Duration(milliseconds: 70);

  static const String keyClickAsset = 'assets/sounds/key_click.wav';
  static const String sendAsset = 'assets/sounds/send.wav';
  static const String receivedAsset = 'assets/sounds/received.wav';
  static const String dolphinAsset = 'assets/sounds/dolphin.wav';

  bool get isEnabled => _isEnabled();

  Future<void> _play(String asset) async {
    if (!_isEnabled()) return;
    try {
      await _player.play(asset);
    } catch (_) {
      // Sounds are cosmetic: never let playback break the send/receive
      // flow that triggered them.
    }
  }

  /// Soft click for a composer keystroke. Throttled: at most one click
  /// per [keyClickThrottle]; the rest are dropped, not queued.
  Future<void> playKeyClick() async {
    final DateTime now = DateTime.now();
    if (now.difference(_lastKeyClick) < keyClickThrottle) return;
    _lastKeyClick = now;
    await _play(keyClickAsset);
  }

  /// Short swoosh when a message is sent (regular chat + AI chat).
  Future<void> playSend() => _play(sendAsset);

  /// Soft ding for an incoming message. Callers skip it when the
  /// message's conversation is open on screen (same rule as the
  /// foreground-push suppression) and for the user's own messages.
  Future<void> playReceived() => _play(receivedAsset);

  /// Soft whoosh for the dolphin quick-reaction send.
  Future<void> playDolphin() => _play(dolphinAsset);
}
