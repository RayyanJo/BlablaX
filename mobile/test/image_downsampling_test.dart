import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/features/ai/data/models/ai_models.dart';
import 'package:blablax/features/ai/presentation/providers/ai_provider.dart';
import 'package:blablax/features/auth/data/models/auth_models.dart';
import 'package:blablax/features/auth/data/models/active_session.dart';
import 'package:blablax/features/auth/data/repositories/auth_repository.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/chat/presentation/widgets/message_bubble.dart';
import 'package:blablax/features/media/data/media_uploader.dart';
import 'package:blablax/features/media/data/my_media_repository.dart';
import 'package:blablax/features/media/data/stories_repository.dart';
import 'package:blablax/features/media/presentation/providers/media_providers.dart';
import 'package:blablax/features/media/presentation/widgets/full_screen_image_viewer.dart';
import 'package:blablax/features/my_blablax/presentation/screens/my_blablax_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

// Regression tests for the My Media black-screen bug (2026-12-09):
// an original-quality phone photo (e.g. 4032x3024) was decoded at FULL
// resolution twice — once in the My Media grid tile, once in the
// full-screen viewer — with no downsampling anywhere, so the two full
// copies (~96 MB for 12 MP) exhausted texture/memory headroom and the
// whole Flutter surface went black (no AppBar, Back dead, force-close
// needed). The fix downsamples every image in these flows to what the
// screen can actually display. These tests pin the downsampling
// parameters structurally (stubbed providers, never real network).

const String _photoUrl = 'https://cdn.example.com/original-photo.jpg';

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Widget _localized(Widget child) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: child,
  );
}

// Phone-sized viewport via the test view: 390 logical px wide x dpr 3
// = 1170 px — the viewer must downsample to exactly that (capped at
// 1440). (An outer MediaQuery wrapper would not work: MaterialApp
// inserts its own MediaQuery from the view, shadowing it.)

// ---- Fakes for the MyBlablaX screen -------------------------------

class _FakeUploader extends MediaUploader {
  _FakeUploader() : super(Dio());

  @override
  Future<String> resolveUrl(String mediaIdOrUrl) async => _photoUrl;
}

class _FakeStoriesNotifier extends StoriesFeedNotifier {
  @override
  Future<List<StoryFeedGroup>> build() async => <StoryFeedGroup>[];
}

class _FakeArchivedNotifier extends ArchivedConversationsNotifier {
  @override
  Future<List<Conversation>> build() async => <Conversation>[];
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
  Future<UserModel> getCurrentUser() async => _me;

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

final UserModel _me = UserModel(
  id: 'u1',
  displayName: 'Me',
  email: 'me@blablax.local',
  createdAt: DateTime(2026, 12, 2),
);

class _SavedSessionStorage extends SecureStorageService {
  @override
  Future<String?> readRefreshToken() async => 'refresh-token';

  @override
  Future<void> clearAuth() async {}
}

Future<void> _pumpMyBlablaXScreen(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        myMediaProvider.overrideWith(
          (Ref ref) async => const <MyMediaAsset>[
            MyMediaAsset(
              id: 'media-1',
              mimeType: 'image/jpeg',
              mediaType: 'image',
              fileName: 'photo.jpg',
              status: 'ready',
            ),
          ],
        ),
        mediaUploaderProvider.overrideWithValue(_FakeUploader()),
        storiesFeedProvider.overrideWith(() => _FakeStoriesNotifier()),
        archivedConversationsProvider
            .overrideWith(() => _FakeArchivedNotifier()),
        usageProvider.overrideWith(
          (Ref ref) async =>
              const AiUsage(tokensUsed: 0, quota: 0, costEstimate: 0),
        ),
        authProvider.overrideWith(
          (Ref ref) {
            final AuthNotifier notifier = AuthNotifier(
              _FakeAuthRepository(),
              _SavedSessionStorage(),
            );
            Future<void>.microtask(notifier.restoreSession);
            return notifier;
          },
        ),
      ],
      child: _localized(const MyBlablaXScreen()),
    ),
  );
  await _settle(tester);
}

void main() {
  group('Image downsampling (black-screen regression)', () {
    testWidgets('viewer downsamples to screen width x dpr (capped 1440)',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _localized(
          const FullScreenImageViewer(imageUrl: _photoUrl),
        ),
      );
      // Bounded pumps, not pumpAndSettle: the placeholder spinner
      // animates forever while the stubbed network image fails.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final CachedNetworkImage image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      // 390 logical px x dpr 3 = 1170 px.
      expect(image.memCacheWidth, 1170);
      expect(image.maxWidthDiskCache, 1170);
    });

    testWidgets('chat bubble thumbnail is downsampled to its 200px width',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        _localized(
          Scaffold(
            body: MessageBubble(
              message: Message(
                id: 'm1',
                conversationId: 'c1',
                senderId: 'u2',
                type: MessageType.image,
                mediaId: 'media-1',
                mediaUrl: _photoUrl,
                createdAt: DateTime(2026, 12, 2, 10, 0),
              ),
              isMine: false,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final CachedNetworkImage image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      // 200 logical px x dpr 3 = 600 px.
      expect(image.memCacheWidth, 600);
      expect(image.maxWidthDiskCache, 600);
    });

    testWidgets('My Media tile downsamples its thumbnail',
        (WidgetTester tester) async {
      await _pumpMyBlablaXScreen(tester);

      final Image tile = tester.widget<Image>(find.byType(Image));
      // Image.network(cacheWidth/cacheHeight: ...) wraps the network
      // image in a ResizeImage provider — that is where the values live.
      final ResizeImage resized = tile.image as ResizeImage;
      expect(resized.width, 400);
      expect(resized.height, 400);
    });

    testWidgets(
        'tapping a tile opens exactly one viewer and Back returns to the grid',
        (WidgetTester tester) async {
      await _pumpMyBlablaXScreen(tester);

      expect(find.byType(Image), findsOneWidget);
      await tester.tap(find.byType(Image));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Exactly one viewer route: a double-push would show two.
      expect(find.byType(FullScreenImageViewer), findsOneWidget);
      expect(find.byType(CachedNetworkImage), findsOneWidget);
      expect(
        tester
            .widget<CachedNetworkImage>(find.byType(CachedNetworkImage))
            .memCacheWidth,
        isNotNull,
      );

      // Back pops the viewer and returns to the grid. Settle (not one
      // short pump): the 300 ms pop transition keeps the route in the
      // tree until it finishes.
      await tester.pageBack();
      await _settle(tester);
      expect(find.byType(FullScreenImageViewer), findsNothing);
      expect(find.byType(Image), findsOneWidget);
    });
  });
}
