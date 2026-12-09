import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/auth/data/models/active_session.dart';
import 'package:blablax/features/auth/data/models/auth_models.dart';
import 'package:blablax/features/auth/data/repositories/auth_repository.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/settings/presentation/screens/active_sessions_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// Serves canned sessions; revoke removes the session from the list
/// (mirroring the backend contract: 200 `{ok: true}`).
class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({required List<ActiveSession> sessions})
      : _sessions = List<ActiveSession>.of(sessions);

  final List<ActiveSession> _sessions;
  final List<String> revokedIds = <String>[];

  @override
  Future<List<ActiveSession>> listSessions() async =>
      List<ActiveSession>.of(_sessions);

  @override
  Future<void> revokeSession(String sessionId) async {
    revokedIds.add(sessionId);
    _sessions.removeWhere((ActiveSession s) => s.id == sessionId);
  }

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
  Future<void> logout({required String refreshToken}) =>
      throw UnimplementedError();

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
  Future<UserModel> getCurrentUser() => throw UnimplementedError();

  @override
  Future<UserModel> updateProfile({String? displayName, String? bio}) =>
      throw UnimplementedError();

  @override
  Future<UserModel> setAvatar({required String mediaId}) =>
      throw UnimplementedError();
}

List<ActiveSession> _cannedSessions() {
  final DateTime now = DateTime.now();
  return <ActiveSession>[
    ActiveSession(
      id: 's-current',
      createdAt: now.subtract(const Duration(days: 2)),
      lastUsedAt: now,
      current: true,
      userAgent: 'BlablaX Android 14',
      ip: '1.2.3.4',
    ),
    ActiveSession(
      id: 's-other-1',
      createdAt: now.subtract(const Duration(days: 5)),
      lastUsedAt: now.subtract(const Duration(days: 1)),
      current: false,
      userAgent: 'BlablaX iOS 18',
      ip: '5.6.7.8',
    ),
    ActiveSession(
      id: 's-other-2',
      createdAt: now.subtract(const Duration(days: 9)),
      lastUsedAt: null,
      current: false,
      userAgent: '',
      ip: '',
    ),
  ];
}

Future<void> _pumpScreen(
  WidgetTester tester,
  _FakeAuthRepository repository,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        authRepositoryProvider.overrideWithValue(repository),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: ActiveSessionsScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// Bounded pumps instead of pumpAndSettle: the screen's
/// RefreshIndicator / progress animation must not be awaited forever.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('lists sessions, marks the current device, hides its End button',
      (WidgetTester tester) async {
    final _FakeAuthRepository repository =
        _FakeAuthRepository(sessions: _cannedSessions());
    await _pumpScreen(tester, repository);

    expect(find.text('Active sessions'), findsOneWidget);
    // The 5-session cap note is shown at the top.
    expect(
      find.text(
        'You can have up to 5 active sessions. When you sign in on a '
        'new device beyond that, the oldest session is ended '
        'automatically.',
      ),
      findsOneWidget,
    );
    expect(find.text('BlablaX Android 14'), findsOneWidget);
    expect(find.text('BlablaX iOS 18'), findsOneWidget);
    // A session with no user agent shows the fallback label.
    expect(find.text('Unknown device'), findsOneWidget);
    // Exactly one "This device" chip, and End buttons only for the
    // two other sessions — never for the current one.
    expect(find.text('This device'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'End'), findsNWidgets(2));
    // Last-used line renders for sessions that have a timestamp.
    expect(find.textContaining('Last used'), findsNWidgets(2));
  });

  testWidgets('ending a session removes it from the list',
      (WidgetTester tester) async {
    final _FakeAuthRepository repository =
        _FakeAuthRepository(sessions: _cannedSessions());
    await _pumpScreen(tester, repository);

    // End the iOS session: confirm dialog first, then the row is gone.
    await tester.tap(find.widgetWithText(TextButton, 'End').first);
    await _settle(tester);
    expect(
      find.text('End this session? That device will be signed out.'),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('End'),
      ),
    );
    await _settle(tester);

    expect(repository.revokedIds, <String>['s-other-1']);
    expect(find.text('BlablaX iOS 18'), findsNothing);
    expect(find.text('BlablaX Android 14'), findsOneWidget);
    expect(find.text('Session ended'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'End'), findsOneWidget);
  });

  testWidgets('cancelling the confirm dialog ends nothing',
      (WidgetTester tester) async {
    final _FakeAuthRepository repository =
        _FakeAuthRepository(sessions: _cannedSessions());
    await _pumpScreen(tester, repository);

    await tester.tap(find.widgetWithText(TextButton, 'End').first);
    await _settle(tester);
    await tester.tap(find.text('Cancel'));
    await _settle(tester);

    expect(repository.revokedIds, isEmpty);
    expect(find.text('BlablaX iOS 18'), findsOneWidget);
  });
}
