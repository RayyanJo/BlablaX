import 'dart:async';

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/network/socket_service.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/features/auth/data/models/auth_models.dart';
import 'package:blablax/features/auth/data/repositories/auth_repository.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/data/models/starred_message.dart';
import 'package:blablax/features/chat/data/repositories/chat_repository.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/chat/presentation/providers/realtime_chat.dart';
import 'package:blablax/features/chat/presentation/screens/chat_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// Records socket emits instead of talking to a server.
class _FakeSocketService extends SocketService {
  final List<(String, dynamic)> emitted = <(String, dynamic)>[];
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
  void emit(String event, [dynamic data]) {
    emitted.add((event, data));
  }

  @override
  void on(String event, void Function(dynamic data) handler) {}

  void disposeFake() {
    unawaited(_states.close());
  }
}

/// Serves canned conversations/messages; every other call is untested
/// here and throws.
class _FakeChatRepository implements ChatRepository {
  List<Message> messages = <Message>[];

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
  }) =>
      throw UnimplementedError();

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
  }) =>
      throw UnimplementedError();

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
  Future<UserModel> getCurrentUser() => throw UnimplementedError();
}

/// Bounded pumps instead of pumpAndSettle: the typing indicator's
/// animation repeats forever (even with nobody typing), so
/// pumpAndSettle would never settle.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Home screen with a button that pushes the chat: Back must return
/// here. Pushing (instead of `home: ChatScreen`) is what makes a
/// system-Back pop observable at all — the root route can never pop.
Future<void> _pumpHome(
  WidgetTester tester,
  _FakeChatRepository repository,
  _FakeSocketService socket,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        socketServiceProvider.overrideWithValue(socket),
        chatRepositoryProvider.overrideWithValue(repository),
        authProvider.overrideWith(
          (Ref ref) => AuthNotifier(
            _FakeAuthRepository(),
            SecureStorageService(),
          ),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const ChatScreen(conversationId: 'c1'),
                    ),
                  );
                },
                child: const Text('Open chat'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
  await tester.tap(find.text('Open chat'));
  await _settle(tester);
  expect(find.byType(TextField), findsOneWidget);
  expect(find.text('Open chat'), findsNothing);
}

/// Simulates the Android system Back button. Returns whether the pop
/// was *handled* (a route popped, or a [PopScope] consumed it, e.g.
/// by closing the emoji picker) — NOT whether a route popped, so call
/// sites must assert on the visible UI, not on this value.
Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await _settle(tester);
}

void main() {
  late _FakeChatRepository repository;
  late _FakeSocketService socket;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    repository = _FakeChatRepository();
    socket = _FakeSocketService();
  });

  tearDown(() {
    socket.disposeFake();
  });

  testWidgets('Back with the picker never opened leaves the chat',
      (WidgetTester tester) async {
    await _pumpHome(tester, repository, socket);

    await _systemBack(tester);

    expect(find.text('Open chat'), findsOneWidget);
  });

  testWidgets(
      'Back with the picker open closes the picker first, then leaves',
      (WidgetTester tester) async {
    await _pumpHome(tester, repository, socket);

    await tester.tap(find.byIcon(Icons.emoji_emotions_outlined));
    await _settle(tester);
    expect(find.byType(EmojiPicker), findsOneWidget);

    // First Back: the picker closes, the chat stays.
    await _systemBack(tester);
    expect(find.byType(EmojiPicker), findsNothing);
    expect(find.byType(TextField), findsOneWidget);

    // Second Back: the chat itself pops.
    await _systemBack(tester);
    expect(find.text('Open chat'), findsOneWidget);
  });

  testWidgets(
      'Back pops immediately after the picker was dismissed by tapping '
      'the composer (keyboard path)', (WidgetTester tester) async {
    await _pumpHome(tester, repository, socket);

    await tester.tap(find.byIcon(Icons.emoji_emotions_outlined));
    await _settle(tester);
    expect(find.byType(EmojiPicker), findsOneWidget);

    // Tapping the composer re-focuses it and closes the picker
    // (WhatsApp behaviour): the flag must not stay stuck true.
    await tester.tap(find.byType(TextField));
    await _settle(tester);
    expect(find.byType(EmojiPicker), findsNothing);

    await _systemBack(tester);
    expect(find.text('Open chat'), findsOneWidget);
  });

  testWidgets(
      'Back pops immediately after the picker was dismissed with its '
      'keyboard button', (WidgetTester tester) async {
    await _pumpHome(tester, repository, socket);

    await tester.tap(find.byIcon(Icons.emoji_emotions_outlined));
    await _settle(tester);
    expect(find.byType(EmojiPicker), findsOneWidget);

    // The picker's own keyboard button (tooltip "Show keyboard"):
    // the emoji grid's bottom bar carries a second button with the
    // same tooltip, so tap the first match — the panel header's,
    // which sits above the grid in the tree.
    await tester.tap(find.byTooltip('Show keyboard').first);
    await _settle(tester);
    expect(find.byType(EmojiPicker), findsNothing);

    await _systemBack(tester);
    expect(find.text('Open chat'), findsOneWidget);
  });

  testWidgets('AppBar Back leaves the chat when the picker is closed',
      (WidgetTester tester) async {
    await _pumpHome(tester, repository, socket);

    await tester.tap(find.byTooltip('Back'));
    await _settle(tester);

    expect(find.text('Open chat'), findsOneWidget);
  });
}
