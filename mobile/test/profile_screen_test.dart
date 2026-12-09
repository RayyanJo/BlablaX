// Tests for the Profile screen (polish round, item 55; photo flow
// batch B): it renders the server's current values, saves via PATCH +
// refresh, shows validation errors, and the photo button opens the
// gallery/camera sheet (the pick itself needs a real device).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/features/auth/data/models/auth_models.dart';
import 'package:blablax/features/auth/data/models/active_session.dart';
import 'package:blablax/features/auth/data/repositories/auth_repository.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/settings/presentation/screens/profile_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

class _FakeAuthRepository implements AuthRepository {
  UserModel user = UserModel(
    id: 'u1',
    displayName: 'Old Name',
    email: 'user@example.com',
    bio: 'Old bio',
    createdAt: DateTime(2026, 1, 1),
  );

  final List<Map<String, String?>> patchCalls = <Map<String, String?>>[];
  final List<String> avatarCalls = <String>[];
  int getCalls = 0;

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
  Future<UserModel> getCurrentUser() async {
    getCalls++;
    return user;
  }

  @override
  Future<UserModel> updateProfile({String? displayName, String? bio}) async {
    patchCalls.add(<String, String?>{
      'displayName': displayName,
      'bio': bio,
    });
    user = user.copyWith(displayName: displayName, bio: bio);
    return user;
  }

  @override
  Future<UserModel> setAvatar({required String mediaId}) async {
    avatarCalls.add(mediaId);
    user = user.copyWith(
      avatarUrl: 'https://example.com/avatar/$mediaId.jpg',
    );
    return user;
  }

  @override
  Future<List<ActiveSession>> listSessions() => throw UnimplementedError();

  @override
  Future<void> revokeSession(String sessionId) => throw UnimplementedError();
}

Future<void> _pumpProfile(
  WidgetTester tester,
  _FakeAuthRepository repository,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        authProvider.overrideWith(
          (Ref ref) => AuthNotifier(
            repository,
            SecureStorageService(),
          ),
        ),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: ProfileScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('renders the current name, email and bio',
      (WidgetTester tester) async {
    final _FakeAuthRepository repository = _FakeAuthRepository();
    await _pumpProfile(tester, repository);

    expect(find.text('Old Name'), findsWidgets);
    expect(find.text('user@example.com'), findsOneWidget);
    expect(find.text('Old bio'), findsOneWidget);
    // The screen re-reads the profile from the server on open.
    expect(repository.getCalls, greaterThanOrEqualTo(1));
  });

  testWidgets('saving calls PATCH then refreshes from the server',
      (WidgetTester tester) async {
    final _FakeAuthRepository repository = _FakeAuthRepository();
    await _pumpProfile(tester, repository);

    await tester.enterText(
      find.byKey(const Key('profileNameField')),
      'New Name',
    );
    await tester.enterText(
      find.byKey(const Key('profileBioField')),
      'New bio',
    );
    await tester.tap(find.byKey(const Key('profileSaveButton')));
    await tester.pumpAndSettle();

    expect(repository.patchCalls, <Map<String, String?>>[
      <String, String?>{'displayName': 'New Name', 'bio': 'New bio'},
    ]);
    // PATCH + the confirming GET after it.
    expect(repository.getCalls, greaterThanOrEqualTo(2));
    expect(find.text('Profile saved'), findsOneWidget);
    expect(find.text('New Name'), findsWidgets);
  });

  testWidgets('empty display name shows a validation error and saves nothing',
      (WidgetTester tester) async {
    final _FakeAuthRepository repository = _FakeAuthRepository();
    await _pumpProfile(tester, repository);

    await tester.enterText(find.byKey(const Key('profileNameField')), '');
    await tester.tap(find.byKey(const Key('profileSaveButton')));
    await tester.pump();

    expect(find.text('Please enter a display name'), findsOneWidget);
    expect(repository.patchCalls, isEmpty);
  });

  testWidgets('photo button opens the gallery/camera sheet, no upload yet',
      (WidgetTester tester) async {
    final _FakeAuthRepository repository = _FakeAuthRepository();
    await _pumpProfile(tester, repository);

    await tester.tap(find.byKey(const Key('profilePhotoButton')));
    await tester.pumpAndSettle();

    expect(find.text('Photo from gallery'), findsOneWidget);
    expect(find.text('Take a photo'), findsOneWidget);
    expect(repository.avatarCalls, isEmpty);
    expect(repository.patchCalls, isEmpty);
  });

  testWidgets(
      'choosing gallery with no picker on this platform is a silent cancel',
      (WidgetTester tester) async {
    final _FakeAuthRepository repository = _FakeAuthRepository();
    await _pumpProfile(tester, repository);

    await tester.tap(find.byKey(const Key('profilePhotoButton')));
    await tester.pumpAndSettle();
    // No method-channel picker exists in widget tests, so the pick
    // resolves to null — exactly like a user cancelling the picker:
    // the sheet closes, nothing uploads, no error is shown.
    await tester.tap(find.text('Photo from gallery'));
    await tester.pumpAndSettle();

    expect(find.text('Photo from gallery'), findsNothing);
    expect(repository.avatarCalls, isEmpty);
  });
}
