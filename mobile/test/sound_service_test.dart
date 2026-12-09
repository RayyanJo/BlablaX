// Tests for the app sounds service (polish round, item 54): the toggle
// persists, nothing plays when off, playback failures never throw, and
// key clicks are throttled.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/features/auth/data/models/auth_models.dart';
import 'package:blablax/features/auth/data/models/active_session.dart';
import 'package:blablax/features/auth/data/repositories/auth_repository.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/settings/data/sound_service.dart';
import 'package:blablax/features/settings/presentation/screens/settings_screen.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

class _RecordingPlayer implements SoundPlayer {
  final List<String> played = <String>[];

  @override
  Future<void> play(String asset) async {
    played.add(asset);
  }
}

class _ThrowingPlayer implements SoundPlayer {
  @override
  Future<void> play(String asset) async {
    throw StateError('no audio session');
  }
}

class _FakeAuthRepository implements AuthRepository {
  @override
  Future<LoginResult> login({
    required String email,
    required String password,
  }) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> register({
    required String displayName,
    required String email,
    required String password,
  }) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> loginWithGoogle({required String idToken}) =>
      throw UnimplementedError();

  @override
  Future<void> logout({required String refreshToken}) async {}

  @override
  Future<AuthSession> refreshSession({
    required String refreshToken,
    UserModel? currentUser,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> requestTwoFactor() => throw UnimplementedError();

  @override
  Future<AuthSession> verifyTwoFactor({required String code}) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> verifyTwoFactorLogin({
    required String email,
    required String password,
    required String code,
  }) =>
      throw UnimplementedError();

  @override
  Future<UserModel> getCurrentUser() async => UserModel(
        id: 'u1',
        displayName: 'Test User',
        email: 'test@example.com',
        createdAt: DateTime(2026, 1, 1),
      );

  @override
  Future<UserModel> updateProfile({String? displayName, String? bio}) =>
      throw UnimplementedError();
  @override
  Future<UserModel> setAvatar({required String mediaId}) =>
      throw UnimplementedError();

  @override
  Future<List<ActiveSession>> listSessions() => throw UnimplementedError();

  @override
  Future<void> revokeSession(String sessionId) => throw UnimplementedError();
}

void main() {
  group('AppSoundService', () {
    test('plays each sound when enabled', () async {
      final _RecordingPlayer player = _RecordingPlayer();
      final AppSoundService sounds = AppSoundService(
        player: player,
        isEnabled: () => true,
      );
      await sounds.playSend();
      await sounds.playReceived();
      await sounds.playDolphin();
      expect(player.played, <String>[
        AppSoundService.sendAsset,
        AppSoundService.receivedAsset,
        AppSoundService.dolphinAsset,
      ]);
    });

    test('plays nothing when disabled', () async {
      final _RecordingPlayer player = _RecordingPlayer();
      final AppSoundService sounds = AppSoundService(
        player: player,
        isEnabled: () => false,
      );
      await sounds.playSend();
      await sounds.playReceived();
      await sounds.playDolphin();
      await sounds.playKeyClick();
      expect(player.played, isEmpty);
    });

    test('a failing player never throws', () async {
      final AppSoundService sounds = AppSoundService(
        player: _ThrowingPlayer(),
        isEnabled: () => true,
      );
      await sounds.playSend();
      await sounds.playReceived();
      await sounds.playKeyClick();
    });

    test('key clicks are throttled', () async {
      final _RecordingPlayer player = _RecordingPlayer();
      final AppSoundService sounds = AppSoundService(
        player: player,
        isEnabled: () => true,
      );
      await sounds.playKeyClick();
      await sounds.playKeyClick();
      await sounds.playKeyClick();
      expect(player.played, <String>[AppSoundService.keyClickAsset]);
      await Future<void>.delayed(AppSoundService.keyClickThrottle +
          const Duration(milliseconds: 20));
      await sounds.playKeyClick();
      expect(player.played.length, 2);
    });
  });

  group('sounds toggle persistence', () {
    test('defaults to ON and round-trips through SharedPreferences',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      expect(await loadSavedSoundEnabled(), isTrue);
      await persistSoundEnabled(false);
      expect(await loadSavedSoundEnabled(), isFalse);
      await persistSoundEnabled(true);
      expect(await loadSavedSoundEnabled(), isTrue);
    });

    testWidgets('Settings Sounds switch flips the persisted toggle',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            authProvider.overrideWith(
              (Ref ref) => AuthNotifier(
                _FakeAuthRepository(),
                SecureStorageService(),
              ),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The Sounds section sits below the fold in the lazy ListView;
      // scroll it into view before looking for the switch.
      await tester.scrollUntilVisible(find.text('App sounds'), 300);
      await tester.pumpAndSettle();

      final Finder soundsSwitch = find.ancestor(
        of: find.text('App sounds'),
        matching: find.byType(SwitchListTile),
      );
      expect(soundsSwitch, findsOneWidget);
      expect(
        tester.widget<SwitchListTile>(soundsSwitch).value,
        isTrue,
      );
      await tester.tap(soundsSwitch);
      await tester.pump();
      expect(
        tester.widget<SwitchListTile>(soundsSwitch).value,
        isFalse,
      );
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('blablax_sounds_enabled'), isFalse);
    });
  });
}
