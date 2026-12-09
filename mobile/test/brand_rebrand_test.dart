import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/core/theme/app_theme.dart';
import 'package:blablax/core/theme/brand_background.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/auth/data/models/active_session.dart';
import 'package:blablax/features/auth/data/models/auth_models.dart';
import 'package:blablax/features/auth/data/repositories/auth_repository.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/auth/presentation/screens/login_screen.dart';
import 'package:blablax/features/auth/presentation/screens/splash_screen.dart';
import 'package:blablax/features/chat/presentation/widgets/dolphin_widgets.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// Widget tests for the B+dolphin rebrand (2026-12-09 12:18, Ibrahim
/// approved mockup v4): the deep-blue identity gradient is shared by
/// the icon, splash and login (same stops, zero shade drift); the
/// logo has a blue variant for light surfaces and a white variant
/// for the deep-blue surfaces; splash + login show the white logo
/// on the gradient + waves with their layout untouched.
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
  @override
  Future<List<ActiveSession>> listSessions() => throw UnimplementedError();
  @override
  Future<void> revokeSession(String sessionId) => throw UnimplementedError();
}

Future<List<String>> _logoAssets(
  WidgetTester tester,
  Widget widget, {
  ThemeData? theme,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.lightTheme,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(body: Center(child: widget)),
    ),
  );
  // Two pumps: the second settles MaterialApp's AnimatedTheme
  // transition, so Theme.of(context).brightness is the new theme's
  // (a single pump leaves the interpolation at t=0, i.e. the OLD
  // brightness — the auto variant would read stale).
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return tester
      .widgetList<Image>(find.byType(Image))
      .map((Image image) => (image.image as AssetImage).assetName)
      .toList();
}

void main() {
  group('deep-blue identity gradient (approved mockup v4)', () {
    test('stops are the sampled mockup bands, top to bottom', () {
      expect(BlablaXColors.brandDeepTop, const Color(0xFF082061));
      expect(BlablaXColors.brandDeepMid, const Color(0xFF0D2C74));
      expect(BlablaXColors.brandDeepBottom, const Color(0xFF0A2566));
      expect(
        BlablaXColors.brandDeepGradient.colors,
        const <Color>[
          Color(0xFF082061),
          Color(0xFF0D2C74),
          Color(0xFF0A2566),
        ],
      );
      expect(
        BlablaXColors.brandDeepGradient.stops,
        const <double>[0.0, 0.5, 1.0],
      );
    });

    test('the B blue is the flat sampled colour from the upload', () {
      expect(BlablaXColors.logoBlue, const Color(0xFF1365D7));
    });

    testWidgets('BrandBackground paints the gradient + waves',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: BrandBackground(
            child: Text('content'),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('content'), findsOneWidget);
      final Container container =
          tester.widget<Container>(find.byType(Container).first);
      final BoxDecoration decoration =
          container.decoration! as BoxDecoration;
      expect(decoration.gradient, BlablaXColors.brandDeepGradient);
      expect(find.byType(CustomPaint), findsWidgets);
    });
  });

  group('DolphinLogo variants', () {
    testWidgets('pinned light is the blue B in any theme',
        (WidgetTester tester) async {
      final List<String> assets = await _logoAssets(
        tester,
        const DolphinLogo(size: 64, variant: BlablaXLogoVariant.light),
        theme: AppTheme.darkTheme,
      );
      expect(assets, contains(kDolphinLogoAsset));
      expect(assets, isNot(contains(kDolphinLogoWhiteAsset)));
    });

    testWidgets('pinned dark is the white B in any theme',
        (WidgetTester tester) async {
      final List<String> assets = await _logoAssets(
        tester,
        const DolphinLogo(size: 64, variant: BlablaXLogoVariant.dark),
        theme: AppTheme.lightTheme,
      );
      expect(assets, contains(kDolphinLogoWhiteAsset));
      expect(assets, isNot(contains(kDolphinLogoAsset)));
    });

    testWidgets('auto follows brightness: blue on light, white on dark',
        (WidgetTester tester) async {
      final List<String> light = await _logoAssets(
        tester,
        const DolphinLogo(size: 64),
        theme: AppTheme.lightTheme,
      );
      expect(light, contains(kDolphinLogoAsset));
      final List<String> dark = await _logoAssets(
        tester,
        const DolphinLogo(size: 64),
        theme: AppTheme.darkTheme,
      );
      expect(dark, contains(kDolphinLogoWhiteAsset));
    });
  });

  group('splash screen (rebrand 2026-12-09)', () {
    testWidgets('white B logo on the deep gradient + waves',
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
            home: SplashScreen(),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('splash-logo')), findsOneWidget);
      expect(find.byType(BrandBackground), findsOneWidget);
      final List<String> assets = tester
          .widgetList<Image>(find.byType(Image))
          .map((Image image) => (image.image as AssetImage).assetName)
          .toList();
      expect(assets, contains(kDolphinLogoWhiteAsset));
      // Slogan is white on the deep blue (not the old dark-on-white).
      final Text slogan =
          tester.widget<Text>(find.byKey(const Key('splash-slogan')));
      expect(slogan.style?.color, Colors.white);
    });
  });

  group('login screen (rebrand 2026-12-09)', () {
    testWidgets('white B logo + deep background, form unchanged',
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
            home: LoginScreen(),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('login-logo')), findsOneWidget);
      expect(find.byType(BrandBackground), findsOneWidget);
      final List<String> assets = tester
          .widgetList<Image>(find.byType(Image))
          .map((Image image) => (image.image as AssetImage).assetName)
          .toList();
      expect(assets, contains(kDolphinLogoWhiteAsset));
      // Layout, fields, buttons and texts are exactly as before.
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Sign in to continue to BlablaX.'), findsOneWidget);
      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(find.text('Sign in'), findsOneWidget);
      expect(
          find.text("Don't have an account? Create one"), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
    });
  });
}
