import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/network/socket_service.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/features/auth/data/repositories/auth_repository.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/data/repositories/chat_repository.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/chat/presentation/providers/realtime_chat.dart';
import 'package:blablax/features/chat/presentation/screens/chat_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// Records socket emits instead of talking to a server.
class _FakeSocketService extends SocketService {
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

/// Serves canned data; anything untested here throws (the screen must
/// not call it during this test). noSuchMethod covers the rest of the
/// ChatRepository interface.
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

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');

  @override
  Future<List<Conversation>> getConversations() async => const <Conversation>[];

  @override
  Future<Conversation> getConversation(String conversationId) async {
    return Conversation(
      id: conversationId,
      title: 'Test',
      isGroup: false,
      updatedAt: DateTime(2026, 12, 9, 10, 0),
      participantIds: const <String>['u1', 'u2'],
    );
  }

  @override
  Future<List<Message>> getMessages(
    String conversationId, {
    String? before,
    int limit = 50,
  }) async =>
      const <Message>[];
}

class _FakeAuthRepository implements AuthRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

/// Bounded pumps instead of pumpAndSettle: the typing indicator's
/// animation repeats forever, so pumpAndSettle would never settle.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pumpChatScreen(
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

void main() {
  group('shouldShowAiMentionSuggestion', () {
    test('shows for @, @a and @ai at the word being typed', () {
      expect(shouldShowAiMentionSuggestion('@', 1), isTrue);
      expect(shouldShowAiMentionSuggestion('@a', 2), isTrue);
      expect(shouldShowAiMentionSuggestion('@ai', 3), isTrue);
      expect(shouldShowAiMentionSuggestion('hello @', 7), isTrue);
      expect(shouldShowAiMentionSuggestion('hello @a how', 8), isTrue);
    });

    test('hides for other words, longer prefixes and emails', () {
      expect(shouldShowAiMentionSuggestion('', 0), isFalse);
      expect(shouldShowAiMentionSuggestion('hello', 5), isFalse);
      expect(shouldShowAiMentionSuggestion('@aix', 4), isFalse);
      expect(shouldShowAiMentionSuggestion('@bot', 4), isFalse);
      expect(shouldShowAiMentionSuggestion('email a@ai.com', 14), isFalse);
      expect(shouldShowAiMentionSuggestion('@ai hello', 9), isFalse);
    });
  });

  group('insertAiMention', () {
    test('replaces the @ word with "@AI " and puts the cursor after it', () {
      final TextEditingValue out = insertAiMention(
        const TextEditingValue(
          text: 'hello @a',
          selection: TextSelection.collapsed(offset: 8),
        ),
      );
      expect(out.text, 'hello @AI ');
      expect(out.selection.extentOffset, 10);
    });

    test('works at the start of the composer', () {
      final TextEditingValue out = insertAiMention(
        const TextEditingValue(
          text: '@',
          selection: TextSelection.collapsed(offset: 1),
        ),
      );
      expect(out.text, '@AI ');
      expect(out.selection.extentOffset, 4);
    });
  });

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

  testWidgets('typing @ shows the AI suggestion; tapping inserts @AI ',
      (WidgetTester tester) async {
    await _pumpChatScreen(tester, repository, socket);

    expect(find.text('@AI'), findsNothing);

    await tester.enterText(find.byType(TextField), '@');
    await tester.pump();

    expect(find.text('@AI'), findsOneWidget);
    expect(find.text('Ask the AI assistant'), findsOneWidget);

    await tester.tap(find.text('@AI'));
    await tester.pump();

    final TextField field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller?.text, '@AI ');
    // The suggestion is gone once inserted.
    expect(find.text('Ask the AI assistant'), findsNothing);
  });

  testWidgets('typing a plain word shows no AI suggestion',
      (WidgetTester tester) async {
    await _pumpChatScreen(tester, repository, socket);

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();

    expect(find.text('@AI'), findsNothing);
  });
}
