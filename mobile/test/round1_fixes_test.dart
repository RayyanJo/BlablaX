import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/network/socket_service.dart';
import 'package:blablax/core/router/app_router.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/features/ai/presentation/screens/council_list_screen.dart';
import 'package:blablax/features/auth/data/models/auth_models.dart';
import 'package:blablax/features/auth/data/models/active_session.dart';
import 'package:blablax/features/auth/data/repositories/auth_repository.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/data/models/starred_message.dart';
import 'package:blablax/features/chat/data/repositories/chat_repository.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/chat/presentation/providers/realtime_chat.dart';
import 'package:blablax/features/chat/presentation/screens/chat_screen.dart';
import 'package:blablax/features/chat/presentation/widgets/emoji_picker_panel.dart';
import 'package:blablax/features/chat/presentation/widgets/message_bubble.dart';
import 'package:blablax/features/contacts/data/added_contacts_store.dart';
import 'package:blablax/features/contacts/data/repositories/contacts_repository.dart';
import 'package:blablax/features/media/data/my_media_repository.dart';
import 'package:blablax/features/settings/data/notification_preferences.dart';
import 'package:blablax/features/settings/presentation/screens/settings_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// Round 1 fixes — one test per changed flow where a test exists for
/// that screen (logout, emoji, delete for non-text, theme persistence,
/// council route). Repository-level tests use a canned Dio so no
/// network is touched.

// ------------------------------------------------------------------
// Fakes
// ------------------------------------------------------------------

class _RecordingSocketService extends SocketService {
  final StreamController<SocketConnectionState> _states =
      StreamController<SocketConnectionState>.broadcast();
  bool _connected = false;

  @override
  bool get isConnected => _connected;

  @override
  Stream<SocketConnectionState> get connectionState => _states.stream;

  @override
  Future<void> connect() async {
    _connected = true;
  }

  @override
  void emit(String event, [dynamic data]) {}

  @override
  void on(String event, void Function(dynamic data) handler) {}

  void disposeFake() {
    unawaited(_states.close());
  }
}

class _RecordingChatRepository implements ChatRepository {
  @override
  Future<Conversation> removeParticipant({
    required String conversationId,
    required String userId,
  }) =>
      throw UnimplementedError();

  @override
  Future<Conversation> setParticipantRole({
    required String conversationId,
    required String userId,
    required String role,
  }) =>
      throw UnimplementedError();

  @override
  Future<bool> setMuted({
    required String conversationId,
    required bool muted,
  }) =>
      throw UnimplementedError();

  List<Message> messages = <Message>[];
  final List<String> deletedMessageIds = <String>[];

  @override
  Future<List<Conversation>> getConversations() async =>
      const <Conversation>[];

  @override
  Future<List<Message>> getMessages(
    String conversationId, {
    String? before,
    int limit = 50,
  }) async =>
      List<Message>.of(messages);

  @override
  Future<Message> sendMessage({
    required String conversationId,
    required MessageType type,
    String? text,
    String? mediaId,
    String? replyToId,
  }) async =>
      throw UnimplementedError();

  @override
  Future<Conversation> getConversation(String conversationId) =>
      throw UnimplementedError();

  @override
  Future<Conversation> createConversation({
    required List<String> participantIds,
    String? title,
    bool isGroup = false,
  }) =>
      throw UnimplementedError();

  @override
  Future<Conversation> addParticipant({
    required String conversationId,
    required String userId,
    String role = 'member',
  }) =>
      throw UnimplementedError();

  @override
  Future<List<Message>> searchMessages(String query, {int limit = 20}) =>
      throw UnimplementedError();

  @override
  Future<void> markRead({
    required String conversationId,
    required String messageId,
  }) async {}

  @override
  Future<List<MessageReaction>> toggleReaction({
    required String conversationId,
    required String messageId,
    required String emoji,
  }) =>
      throw UnimplementedError();

  @override
  Future<Message> editMessage({
    required String conversationId,
    required String messageId,
    required String text,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> deleteMessage({
    required String conversationId,
    required String messageId,
  }) async {
    deletedMessageIds.add(messageId);
  }

  @override
  Future<Conversation> setDisappearing({
    required String conversationId,
    required int? seconds,
  }) =>
      throw UnimplementedError();

  @override
  Future<bool> toggleStar({
    required String conversationId,
    required String messageId,
  }) =>
      throw UnimplementedError();

  @override
  Future<StarredPage> listStarred({
    int limit = 50,
    int offset = 0,
    String? query,
  }) =>
      throw UnimplementedError();

  @override
  Future<Conversation> setArchived({
    required String conversationId,
    required bool archived,
  }) =>
      throw UnimplementedError();

  @override
  Future<List<Conversation>> listArchived() => throw UnimplementedError();

  @override
  Future<UserPresence> getPresence(String userId) =>
      throw UnimplementedError();

  @override
  Future<String> uploadMedia({
    required String filename,
    required String contentType,
    required List<int> bytes,
  }) =>
      throw UnimplementedError();

  @override
  Future<String> getMediaUrl(String mediaId) async =>
      'https://example.com/$mediaId.jpg';

  @override
  Future<Conversation> setGroupAvatar({
    required String conversationId,
    required String mediaId,
  }) =>
      throw UnimplementedError();
}

final UserModel _me = UserModel(
  id: 'me',
  displayName: 'Me',
  email: 'me@blablax.local',
  createdAt: DateTime(2026, 12, 3),
);

/// Auth repo that restores a session for 'me' and records logouts.
class _RecordingAuthRepository implements AuthRepository {
  String? loggedOutRefreshToken;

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
  Future<void> logout({required String refreshToken}) async {
    loggedOutRefreshToken = refreshToken;
  }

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

class _SavedSessionStorage extends SecureStorageService {
  @override
  Future<String?> readRefreshToken() async => 'refresh-token';

  @override
  Future<void> clearAuth() async {}
}

class _FakeNotificationPreferencesRepository
    implements NotificationPreferencesRepository {
  NotificationPreferences prefs = const NotificationPreferences(
    messages: true,
    groups: true,
    calls: true,
    mentions: true,
  );
  final List<Map<String, dynamic>> patches = <Map<String, dynamic>>[];

  @override
  Future<NotificationPreferences> getPreferences() async => prefs;

  @override
  Future<NotificationPreferences> updateMessagePreferences({
    required bool enabled,
  }) async {
    patches.add(<String, dynamic>{'messages': enabled, 'groups': enabled});
    prefs = NotificationPreferences(
      messages: enabled,
      groups: enabled,
      calls: true,
      mentions: true,
    );
    return prefs;
  }
}

/// Canned Dio: every request is answered from [handler], nothing hits
/// the network. The handler returns a [Response] to answer, or a
/// [DioException] to fail the request with.
Dio _cannedDio(
  FutureOr<Object> Function(RequestOptions options) handler,
) {
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://example.com/api/v1'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (RequestOptions options, RequestInterceptorHandler h) async {
        final Object result = await handler(options);
        if (result is DioException) {
          h.reject(result);
        } else {
          h.resolve(result as Response<dynamic>);
        }
      },
    ),
  );
  return dio;
}

Response<dynamic> _response(
  RequestOptions options, {
  required int statusCode,
  dynamic data,
}) {
  return Response<dynamic>(
    requestOptions: options,
    statusCode: statusCode,
    data: data,
  );
}

DioException _dioError(RequestOptions options, int statusCode, dynamic data) {
  return DioException(
    requestOptions: options,
    response: _response(options, statusCode: statusCode, data: data),
    type: DioExceptionType.badResponse,
  );
}

// ------------------------------------------------------------------
// Pumps
// ------------------------------------------------------------------

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pumpChatScreen(
  WidgetTester tester,
  _RecordingChatRepository repository,
  _RecordingSocketService socket,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        socketServiceProvider.overrideWithValue(socket),
        chatRepositoryProvider.overrideWithValue(repository),
        authProvider.overrideWith(
          (Ref ref) {
            // Mirror the real provider (auth_provider.dart): restore
            // the saved session once at startup.
            final AuthNotifier notifier = AuthNotifier(
              _RecordingAuthRepository(),
              _SavedSessionStorage(),
            );
            Future<void>.microtask(notifier.restoreSession);
            return notifier;
          },
        ),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: ChatScreen(conversationId: 'c1'),
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _pumpSettingsScreen(
  WidgetTester tester,
  _RecordingAuthRepository authRepository,
  _FakeNotificationPreferencesRepository prefsRepository,
) async {
  final GoRouter router = GoRouter(
    initialLocation: '/',
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext context, GoRouterState state) =>
            const SettingsScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (BuildContext context, GoRouterState state) =>
            const Scaffold(body: Text('Login page')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        authProvider.overrideWith(
          (Ref ref) {
            final AuthNotifier notifier = AuthNotifier(
              authRepository,
              _SavedSessionStorage(),
            );
            Future<void>.microtask(notifier.restoreSession);
            return notifier;
          },
        ),
        notificationPreferencesRepositoryProvider.overrideWithValue(
          prefsRepository,
        ),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // ---- 1. Logout ---------------------------------------------------
  testWidgets('logout calls POST /auth/logout and navigates to /login',
      (WidgetTester tester) async {
    final _RecordingAuthRepository authRepository = _RecordingAuthRepository();
    final _FakeNotificationPreferencesRepository prefsRepository =
        _FakeNotificationPreferencesRepository();
    await _pumpSettingsScreen(tester, authRepository, prefsRepository);

    await tester.scrollUntilVisible(find.text('Log out'), 200);
    await _settle(tester);
    expect(find.text('Log out'), findsOneWidget);
    await tester.tap(find.text('Log out'));
    await _settle(tester);

    expect(authRepository.loggedOutRefreshToken, 'refresh-token');
    expect(find.text('Login page'), findsOneWidget);
  });

  // ---- 2. Emoji button ---------------------------------------------
  testWidgets('emoji button opens the existing picker panel',
      (WidgetTester tester) async {
    final _RecordingChatRepository repository = _RecordingChatRepository();
    final _RecordingSocketService socket = _RecordingSocketService();
    addTearDown(socket.disposeFake);
    await _pumpChatScreen(tester, repository, socket);

    expect(find.byType(EmojiPickerPanel), findsNothing);
    await tester.tap(find.byKey(const Key('composerEmojiButton')));
    await _settle(tester);

    expect(find.byType(EmojiPickerPanel), findsOneWidget);
  });

  // ---- 3. Delete for non-text messages ------------------------------
  testWidgets(
      'long-press on my own image message offers Delete but not Edit',
      (WidgetTester tester) async {
    final _RecordingChatRepository repository = _RecordingChatRepository()
      ..messages = <Message>[
        Message(
          id: 'm-img',
          conversationId: 'c1',
          senderId: 'me',
          type: MessageType.image,
          mediaId: 'media1',
          mediaUrl: 'https://example.com/media1.jpg',
          createdAt: DateTime(2026, 12, 3, 10, 0),
        ),
      ];
    final _RecordingSocketService socket = _RecordingSocketService();
    addTearDown(socket.disposeFake);
    await _pumpChatScreen(tester, repository, socket);

    expect(find.byType(MessageBubble), findsOneWidget);
    await tester.longPress(find.byType(MessageBubble));
    await _settle(tester);

    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);

    // Confirm the delete: the repo records it (silent delete).
    await tester.tap(find.text('Delete'));
    await _settle(tester);
    expect(find.text('Delete this message permanently?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await _settle(tester);
    expect(repository.deletedMessageIds, contains('m-img'));
  });

  // ---- 5. Theme persistence -----------------------------------------
  test('theme persistence round-trips through SharedPreferences',
      () async {
    expect(await loadSavedThemeMode(), ThemeMode.light);
    await persistThemeMode(ThemeMode.dark);
    expect(await loadSavedThemeMode(), ThemeMode.dark);
    await persistThemeMode(ThemeMode.system);
    expect(await loadSavedThemeMode(), ThemeMode.system);
  });

  // ---- 11. Image-quality contract ------------------------------------
  test('image-quality choice persists under blablax_image_quality',
      () async {
    expect(await loadSavedImageQuality(), 'compressed');
    await persistImageQuality('original');
    expect(await loadSavedImageQuality(), 'original');
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(imageQualityPrefsKey), 'original');
    await persistImageQuality('compressed');
    expect(await loadSavedImageQuality(), 'compressed');
  });

  // ---- 8. Council route ----------------------------------------------
  test('council routes are registered', () {
    final List<String> paths = <String>[];
    void collect(List<RouteBase> routes) {
      for (final RouteBase route in routes) {
        if (route is GoRoute) {
          paths.add(route.path);
          collect(route.routes);
        }
      }
    }

    collect(appRouter.configuration.routes);
    expect(paths, contains('/council'));
    expect(paths, contains('/council/:councilId'));
  });

  test('CouncilRoom parses the GET /ai/councils view', () {
    final CouncilRoom room = CouncilRoom.fromJson(<String, dynamic>{
      'id': 'c1',
      'topic': 'Improve search',
      'status': 'created',
      'createdAt': '2026-12-08T20:00:00.000Z',
    });
    expect(room.id, 'c1');
    expect(room.topic, 'Improve search');
    expect(room.status, 'created');
    expect(room.createdAt, isNotNull);
  });

  // ---- 4. 2FA ---------------------------------------------------------
  test('login maps 401 TWO_FACTOR_REQUIRED to requiresTwoFactor',
      () async {
    final AuthRepositoryImpl repository = AuthRepositoryImpl(
      _cannedDio((RequestOptions options) async {
        return _dioError(
          options,
          401,
          <String, dynamic>{
            'message': 'Two-factor authentication required',
            'code': 'TWO_FACTOR_REQUIRED',
          },
        );
      }),
    );
    final LoginResult result = await repository.login(
      email: 'a@b.c',
      password: 'secret',
    );
    expect(result.requiresTwoFactor, isTrue);
    expect(result.session, isNull);
  });

  test('verifyTwoFactorLogin posts email+password+code and parses the session',
      () async {
    Map<String, dynamic>? sentBody;
    String? sentPath;
    final AuthRepositoryImpl repository = AuthRepositoryImpl(
      _cannedDio((RequestOptions options) async {
        sentPath = options.path;
        sentBody = (options.data as Map<String, dynamic>?) ?? <String, dynamic>{};
        return _response(
          options,
          statusCode: 200,
          data: <String, dynamic>{
            'user': <String, dynamic>{
              'id': 'u1',
              'displayName': 'Test',
              'email': 'a@b.c',
              'createdAt': '2026-12-08T20:00:00.000Z',
            },
            'tokens': <String, dynamic>{
              'accessToken': 'at',
              'refreshToken': 'rt',
            },
          },
        );
      }),
    );
    final AuthSession session = await repository.verifyTwoFactorLogin(
      email: 'a@b.c',
      password: 'secret',
      code: '123456',
    );
    expect(sentPath, '/auth/2fa/verify');
    expect(sentBody?['email'], 'a@b.c');
    expect(sentBody?['password'], 'secret');
    expect(sentBody?['code'], '123456');
    expect(session.accessToken, 'at');
    expect(session.user.id, 'u1');
  });

  // ---- 10. Notification preferences ----------------------------------
  test('notification preferences load and patch messages+groups',
      () async {
    final List<Map<String, dynamic>> patched = <Map<String, dynamic>>[];
    final NotificationPreferencesRepository repository =
        NotificationPreferencesRepository(
      _cannedDio((RequestOptions options) async {
        if (options.method == 'GET') {
          return _response(
            options,
            statusCode: 200,
            data: <String, dynamic>{
              'messages': true,
              'groups': true,
              'calls': true,
              'mentions': true,
            },
          );
        }
        patched.add(
          (options.data as Map<String, dynamic>?) ?? <String, dynamic>{},
        );
        return _response(
          options,
          statusCode: 200,
          data: <String, dynamic>{
            'messages': false,
            'groups': false,
            'calls': true,
            'mentions': true,
          },
        );
      }),
    );
    final NotificationPreferences loaded =
        await repository.getPreferences();
    expect(loaded.messages, isTrue);
    final NotificationPreferences updated =
        await repository.updateMessagePreferences(enabled: false);
    expect(updated.messages, isFalse);
    expect(patched, hasLength(1));
    expect(patched.single['messages'], isFalse);
    expect(patched.single['groups'], isFalse);
  });

  // ---- 6. My Media -----------------------------------------------------
  test('GET /media lists ready assets only', () async {
    final MyMediaRepository repository = MyMediaRepository(
      _cannedDio((RequestOptions options) async {
        expect(options.path, '/media');
        return _response(
          options,
          statusCode: 200,
          data: <dynamic>[
            <String, dynamic>{
              'id': 'a1',
              'mimeType': 'image/jpeg',
              'mediaType': 'image',
              'fileName': 'photo.jpg',
              'fileSizeBytes': 1234,
              'status': 'ready',
              'createdAt': '2026-12-08T20:00:00.000Z',
            },
            <String, dynamic>{
              'id': 'a2',
              'mimeType': 'video/mp4',
              'mediaType': 'video',
              'status': 'uploading',
            },
          ],
        );
      }),
    );
    final List<MyMediaAsset> assets = await repository.listMine();
    expect(assets, hasLength(1));
    expect(assets.single.id, 'a1');
    expect(assets.single.isImage, isTrue);
  });

  // ---- 9. Contacts fallback cleanup -----------------------------------
  test('contacts repository calls only the contract endpoints',
      () async {
    final List<String> paths = <String>[];
    final ContactsRepositoryImpl repository = ContactsRepositoryImpl(
      _cannedDio((RequestOptions options) async {
        paths.add(options.path);
        if (options.path == '/users/u1/public') {
          return _dioError(options, 404, <String, dynamic>{
            'message': 'User not found',
          });
        }
        return _response(options, statusCode: 200, data: <String, dynamic>{});
      }),
    );
    await expectLater(
      repository.getPublicProfile('u1'),
      throwsA(isA<ContactNotFoundException>()),
    );
    // No fallback to GET /users/:id: exactly one request.
    expect(paths, <String>['/users/u1/public']);
  });

  // ---- 7. Remove-contact store -----------------------------------------
  test('AddedContactsStore.remove drops only that id', () async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final AddedContactsStore store = AddedContactsStore(prefs);
    await store.add('u1');
    await store.add('u2');
    await store.remove('u1');
    expect(store.ids, <String>['u2']);
    expect(store.contains('u1'), isFalse);
  });
}
