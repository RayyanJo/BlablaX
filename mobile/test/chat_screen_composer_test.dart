import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/network/socket_service.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/core/theme/design_tokens.dart';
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

  @override
  Future<List<Conversation>> getConversations() async => const <Conversation>[];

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
  }) async {
    final Message sent = Message(
      id: 'm-sent',
      conversationId: conversationId,
      senderId: '',
      type: type,
      text: text,
      createdAt: DateTime(2026, 12, 3, 10, 0),
      status: MessageStatus.sent,
    );
    messages = <Message>[...messages, sent];
    return sent;
  }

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
  Future<UserPresence> getPresence(String userId) => throw UnimplementedError();

  @override
  Future<String> uploadMedia({
    required String filename,
    required String contentType,
    required List<int> bytes,
  }) =>
      throw UnimplementedError();
  @override
  Future<String> getMediaUrl(String mediaId) => throw UnimplementedError();

  @override
  Future<Conversation> setGroupAvatar({
    required String conversationId,
    required String mediaId,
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

Message _message(String id, String text, {String senderId = 'u2'}) {
  return Message(
    id: id,
    conversationId: 'c1',
    senderId: senderId,
    type: MessageType.text,
    text: text,
    createdAt: DateTime(2026, 12, 3, 10, 0),
  );
}

/// Bounded pumps instead of pumpAndSettle: the typing indicator's
/// animation repeats forever (even with nobody typing), so
/// pumpAndSettle would never settle. A few frames resolve the async
/// providers, the draft restore, and sheet/picker animations.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pumpChatScreen(
  WidgetTester tester,
  _FakeChatRepository repository,
  _FakeSocketService socket, {
  Locale locale = const Locale('en'),
}) async {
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
        locale: locale,
        home: const ChatScreen(conversationId: 'c1'),
      ),
    ),
  );
  await _settle(tester);
}

/// The pill container: the composer's rounded box (fixed composer
/// radius + clipping).
Finder _pillFinder() {
  return find.byWidgetPredicate(
    (Widget widget) =>
        widget is Container &&
        widget.clipBehavior == Clip.antiAlias &&
        widget.decoration is BoxDecoration &&
        (widget.decoration as BoxDecoration).borderRadius ==
            BlablaXRadius.composerRadius,
  );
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

  testWidgets(
      'composer matches the white mockup: one pill, + left, '
      'paperclip / mic / send right inside it',
      (WidgetTester tester) async {
    // Pumped in Arabic: the mockup's order (+ left, actions right)
    // must hold even under an RTL ambient — the pill's Row lays out
    // left-to-right explicitly.
    await _pumpChatScreen(
      tester,
      repository,
      socket,
      locale: const Locale('ar'),
    );

    // One single pill holds everything: no icon buttons outside it,
    // no camera button in the bar (it left the bar with the mockup
    // rebuild — see the composer doc in chat_screen). The emoji button
    // is back inside the pill (round 1 restore), between the field and
    // the paperclip.
    expect(_pillFinder(), findsOneWidget);
    expect(find.byIcon(Icons.emoji_emotions_outlined), findsOneWidget);
    expect(find.byIcon(Icons.camera_alt_outlined), findsNothing);
    expect(find.byIcon(Icons.add), findsOneWidget);
    expect(find.byIcon(Icons.attach_file_outlined), findsOneWidget);
    expect(find.byIcon(Icons.mic_outlined), findsOneWidget);
    // Fix round 2026-12-09, item 4: the dolphin quick-reaction
    // button is gone — Send is always shown, even while empty.
    expect(find.byIcon(Icons.send_rounded), findsOneWidget);

    // Visual order, left to right: "+" first, then the text field,
    // then emoji, paperclip, mic, send.
    final double plusX = tester.getTopLeft(find.byIcon(Icons.add)).dx;
    final double fieldX = tester.getTopLeft(find.byType(TextField)).dx;
    final double emojiX = tester
        .getTopLeft(find.byIcon(Icons.emoji_emotions_outlined))
        .dx;
    final double clipX =
        tester.getTopLeft(find.byIcon(Icons.attach_file_outlined)).dx;
    final double micX = tester.getTopLeft(find.byIcon(Icons.mic_outlined)).dx;
    final double sendX = tester.getTopLeft(find.byIcon(Icons.send_rounded)).dx;
    expect(plusX, lessThan(fieldX));
    expect(fieldX, lessThan(emojiX));
    expect(emojiX, lessThan(clipX));
    expect(clipX, lessThan(micX));
    expect(micX, lessThan(sendX));

    // The text field takes most of the row inside the single pill.
    final double fieldWidth = tester.getSize(find.byType(TextField)).width;
    expect(fieldWidth, greaterThan(500));
  });

  testWidgets('Send stays at the far right end while typing',
      (WidgetTester tester) async {
    await _pumpChatScreen(tester, repository, socket);

    // Fix round 2026-12-09, item 4: Send is shown even while the
    // composer is empty (no dolphin button to swap with).
    expect(find.byIcon(Icons.send_rounded), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'hi');
    await tester.pump();

    expect(find.byIcon(Icons.send_rounded), findsOneWidget);
    // Send sits at the far right end, after the mic.
    final double micX = tester.getTopLeft(find.byIcon(Icons.mic_outlined)).dx;
    final double sendX = tester.getTopLeft(find.byIcon(Icons.send_rounded)).dx;
    expect(micX, lessThan(sendX));
  });

  testWidgets('pill radius is identical at one line and seven lines',
      (WidgetTester tester) async {
    await _pumpChatScreen(tester, repository, socket);

    expect(_pillFinder(), findsOneWidget);
    final BorderRadiusGeometry? oneLineRadius =
        (_pillFinder().evaluate().single.widget as Container).decoration
                is BoxDecoration
            ? ((_pillFinder().evaluate().single.widget as Container).decoration
                    as BoxDecoration)
                .borderRadius
            : null;
    expect(oneLineRadius, BlablaXRadius.composerRadius);
    final double oneLineHeight = tester.getSize(_pillFinder()).height;

    // Grow the composer to its 7-line maximum.
    await tester.enterText(
      find.byType(TextField),
      <String>[
        'line one',
        'line two',
        'line three',
        'line four',
        'line five',
        'line six',
        'line seven',
      ].join('\n'),
    );
    await tester.pump();

    expect(_pillFinder(), findsOneWidget);
    final double sevenLineHeight = tester.getSize(_pillFinder()).height;
    expect(sevenLineHeight, greaterThan(oneLineHeight));
    final BorderRadiusGeometry? sevenLineRadius =
        ((_pillFinder().evaluate().single.widget as Container).decoration
                as BoxDecoration)
            .borderRadius;
    // Same fixed radius at every height: no corner ever pokes out of
    // the pill as the text grows.
    expect(sevenLineRadius, oneLineRadius);
    expect(sevenLineRadius, BlablaXRadius.composerRadius);
  });

  testWidgets('long-press offers Copy and copies the message text',
      (WidgetTester tester) async {
    // The test binding has no platform handler for the clipboard
    // channel, so Clipboard.setData would hang forever: mock it and
    // record what was "copied".
    String? clipboardText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall methodCall) async {
        switch (methodCall.method) {
          case 'Clipboard.setData':
            clipboardText = (methodCall.arguments as Map)['text'] as String?;
            return null;
          case 'Clipboard.getData':
            return <String, dynamic>{'text': clipboardText};
          default:
            return null;
        }
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    repository.messages = <Message>[_message('m1', 'hello copy me')];
    await _pumpChatScreen(tester, repository, socket);

    await tester.longPress(find.text('hello copy me'));
    await _settle(tester);

    expect(find.text('Copy'), findsOneWidget);
    await tester.tap(find.text('Copy'));
    await _settle(tester);

    expect(find.text('Copied'), findsOneWidget);
    final ClipboardData? clipboard = await Clipboard.getData('text/plain');
    expect(clipboard?.text, 'hello copy me');
  });

  testWidgets('sending scrolls a scrolled-up list to the newest message',
      (WidgetTester tester) async {
    repository.messages = List<Message>.generate(
      30,
      (int i) => _message('m$i', 'old message number $i with some text'),
    );
    await _pumpChatScreen(tester, repository, socket);

    // The newest message starts visible (reversed list pins to it).
    expect(find.text('old message number 29 with some text'), findsOneWidget);

    // Scroll up to read history: the newest message leaves the screen.
    await tester.fling(find.byType(ListView), const Offset(0, 500), 1000);
    await _settle(tester);
    expect(find.text('old message number 29 with some text'), findsNothing);

    // Send a message: the list must come back to the newest one.
    await tester.enterText(find.byType(TextField), 'typed hello');
    // A pump between typing and tapping: enterText settles via idle(),
    // but after the fling above an older-page load is still completing
    // asynchronously, and the frame that swaps the dolphin button for
    // Send can land after idle() returns. Without this the tap's
    // finder still sees the pre-text tree.
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await _settle(tester);

    expect(find.text('typed hello'), findsOneWidget);
  });
}
