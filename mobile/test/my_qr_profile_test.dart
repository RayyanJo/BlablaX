// My QR section on the Profile screen (QR round): for a signed-in
// user it renders the blue QR with the dolphin centre + the display
// name + Share + Scan actions. The share sheet itself is a platform
// call and is not tapped here; rendering is the assertion.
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
    id: 'd270e9d5-2dd9-4211-a55a-8a83fe1b0627',
    displayName: 'Ibrahim',
    email: 'user@example.com',
    bio: 'Hello',
    createdAt: DateTime(2026, 1, 1),
  );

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
  Future<UserModel> getCurrentUser() async => user;

  @override
  Future<UserModel> updateProfile({String? displayName, String? bio}) async {
    user = user.copyWith(displayName: displayName, bio: bio);
    return user;
  }

  @override
  Future<UserModel> setAvatar({required String mediaId}) async {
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

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('profile shows the QR section for a signed-in user',
      (WidgetTester tester) async {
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
          home: ProfileScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('My QR code'), findsOneWidget);
    expect(find.byKey(const Key('myQrCodeImage')), findsOneWidget);
    expect(find.text('Ibrahim'), findsWidgets);
    expect(find.byKey(const Key('shareQrButton')), findsOneWidget);
    expect(find.text('Share QR code'), findsOneWidget);
    // The scan button sits below the tall QR card in a lazily-built
    // ListView — drag it into view before asserting.
    await tester.drag(find.byType(ListView), const Offset(0, -800));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profileScanQrButton')), findsOneWidget);
    expect(find.text('Scan QR code'), findsOneWidget);
  });
}
