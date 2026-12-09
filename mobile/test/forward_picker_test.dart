import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/data/models/starred_message.dart';
import 'package:blablax/features/chat/data/repositories/chat_repository.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/chat/presentation/widgets/conversation_picker.dart';
import 'package:blablax/features/chat/presentation/widgets/message_bubble.dart';
import 'package:blablax/features/media/data/media_uploader.dart';
import 'package:blablax/features/media/presentation/providers/media_providers.dart';
import 'package:blablax/features/settings/data/sound_service.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// Forward + conversation picker (item 58) and the "Forwarded" label.

class _NoopPlayer implements SoundPlayer {
  @override
  Future<void> play(String asset) async {}
}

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

  final List<MessageType> sentTypes = <MessageType>[];
  final List<String> sentTexts = <String>[];
  final List<String?> sentMediaIds = <String?>[];

  @override
  Future<List<Conversation>> getConversations() async => const <Conversation>[];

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
  Future<List<Message>> getMessages(
    String conversationId, {
    String? before,
    int limit = 50,
  }) async =>
      const <Message>[];

  @override
  Future<Message> sendMessage({
    required String conversationId,
    required MessageType type,
    String? text,
    String? mediaId,
    String? replyToId,
  }) async {
    sentTypes.add(type);
    sentMediaIds.add(mediaId);
    if (text != null) sentTexts.add(text);
    return Message(
      id: 'm-sent-${sentTypes.length}',
      conversationId: conversationId,
      senderId: 'u1',
      type: type,
      text: text,
      mediaId: mediaId,
      mediaUrl: mediaId,
      createdAt: DateTime(2026, 12, 3, 10, 0),
    );
  }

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
  }) =>
      throw UnimplementedError();

  @override
  Future<Conversation> setDisappearing({
    required String conversationId,
    int? seconds,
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
  Future<List<Conversation>> listArchived() async => const <Conversation>[];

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

/// Fake uploader (batch B): records uploads and returns a canned
/// media id instead of touching the network.
class _FakeUploader extends MediaUploader {
  _FakeUploader() : super(Dio());

  final List<String> uploadedPaths = <String>[];

  @override
  Future<MediaUploadResult> uploadFile(
    File file, {
    String? filename,
    String? contentType,
    bool compressImage = true,
    void Function(int sent, int total)? onProgress,
  }) async {
    uploadedPaths.add(file.path);
    return const MediaUploadResult(
      mediaId: 'media-uploaded',
      contentType: 'application/octet-stream',
    );
  }
}

Message _msg(
  String id, {
  MessageType type = MessageType.text,
  String? text,
  String? mediaId,
  String? mediaUrl,
  int? durationSeconds,
}) {
  return Message(
    id: id,
    conversationId: 'c1',
    senderId: 'u2',
    type: type,
    text: text,
    mediaId: mediaId,
    mediaUrl: mediaUrl,
    durationSeconds: durationSeconds,
    createdAt: DateTime(2026, 12, 3, 10, 0),
  );
}

Conversation _conv(String id, String title, {bool isGroup = false}) {
  return Conversation(
    id: id,
    title: title,
    isGroup: isGroup,
    updatedAt: DateTime(2026, 12, 3, 10, 0),
    participantIds: const <String>['u1', 'u2'],
  );
}

class _FakeConversationsNotifier extends ConversationsNotifier {
  @override
  Future<List<Conversation>> build() async => <Conversation>[
        _conv('c1', 'Sara'),
        _conv('c2', 'Work group', isGroup: true),
        _conv('c3', 'Family'),
      ];
}

void main() {
  group('ChatNotifier.forwardMessage (item 58)', () {
    late _FakeChatRepository repository;
    late _FakeUploader uploader;
    late ProviderContainer container;

    setUp(() {
      repository = _FakeChatRepository();
      uploader = _FakeUploader();
      container = ProviderContainer(
        overrides: <Override>[
          chatRepositoryProvider.overrideWithValue(repository),
          mediaUploaderProvider.overrideWithValue(uploader),
          soundServiceProvider.overrideWithValue(
            AppSoundService(
              player: _NoopPlayer(),
              isEnabled: () => false,
            ),
          ),
        ],
      );
    });

    tearDown(() => container.dispose());

    Future<ChatNotifier> notifier() async {
      final ChatNotifier n = container.read(messagesProvider('c1').notifier);
      await container.read(messagesProvider('c1').future);
      return n;
    }

    test('forwards text as a text message, marked forwarded', () async {
      final ChatNotifier n = await notifier();
      final bool ok = await n.forwardMessage(
        _msg('m1', text: 'hello there'),
        senderId: 'u1',
      );
      expect(ok, isTrue);
      expect(repository.sentTypes, <MessageType>[MessageType.text]);
      expect(repository.sentTexts, <String>['hello there']);
      final List<Message> state =
          container.read(messagesProvider('c1')).valueOrNull!;
      expect(state.last.forwarded, isTrue);
      expect(state.last.text, 'hello there');
    });

    test('forwards a dolphin as a dolphin, marked forwarded', () async {
      final ChatNotifier n = await notifier();
      final bool ok = await n.forwardMessage(
        _msg('m1', type: MessageType.dolphin),
        senderId: 'u1',
      );
      expect(ok, isTrue);
      expect(repository.sentTypes, <MessageType>[MessageType.dolphin]);
      final List<Message> state =
          container.read(messagesProvider('c1')).valueOrNull!;
      expect(state.last.forwarded, isTrue);
    });

    test(
        'a voice note whose file is gone is NOT forwarded (no fake '
        'placeholder)', () async {
      final ChatNotifier n = await notifier();
      final bool ok = await n.forwardMessage(
        _msg(
          'm1',
          type: MessageType.voice,
          mediaUrl: '/tmp/does-not-exist-blablax.m4a',
          durationSeconds: 5,
        ),
        senderId: 'u1',
      );
      expect(ok, isFalse);
      expect(repository.sentTypes, isEmpty);
    });

    test('a voice note whose file is on this device forwards as voice',
        () async {
      final File file = File(
        '${Directory.systemTemp.path}/blablax_forward_test.m4a',
      );
      await file.writeAsBytes(<int>[0, 1, 2, 3]);
      addTearDown(() async {
        if (await file.exists()) await file.delete();
      });
      final ChatNotifier n = await notifier();
      final bool ok = await n.forwardMessage(
        _msg(
          'm1',
          type: MessageType.voice,
          mediaUrl: file.path,
          durationSeconds: 5,
        ),
        senderId: 'u1',
      );
      expect(ok, isTrue);
      expect(repository.sentTypes, <MessageType>[MessageType.voice]);
      // Batch B: the local file is uploaded first, and the send
      // carries the ready asset's id — never the local path.
      expect(uploader.uploadedPaths, <String>[file.path]);
      expect(repository.sentMediaIds, <String?>['media-uploaded']);
      final List<Message> state =
          container.read(messagesProvider('c1')).valueOrNull!;
      expect(state.last.forwarded, isTrue);
    });

    test('an image WITH a media id forwards by id, no re-upload', () async {
      final ChatNotifier n = await notifier();
      final bool ok = await n.forwardMessage(
        _msg(
          'm1',
          type: MessageType.image,
          mediaId: 'media-1',
          mediaUrl: 'https://example.com/img.jpg',
        ),
        senderId: 'u1',
      );
      expect(ok, isTrue);
      expect(repository.sentTypes, <MessageType>[MessageType.image]);
      expect(repository.sentMediaIds, <String?>['media-1']);
      expect(uploader.uploadedPaths, isEmpty);
    });

    test('an image without text is NOT forwarded', () async {
      final ChatNotifier n = await notifier();
      final bool ok = await n.forwardMessage(
        _msg('m1', type: MessageType.image, mediaUrl: 'media-1'),
        senderId: 'u1',
      );
      expect(ok, isFalse);
      expect(repository.sentTypes, isEmpty);
    });
  });

  group('ConversationPickerSheet (item 58)', () {
    Future<Conversation?> pumpPicker(
      WidgetTester tester, {
      ConversationPickerMode mode = ConversationPickerMode.forward,
    }) async {
      Conversation? picked;
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            conversationsProvider.overrideWith(_FakeConversationsNotifier.new),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(
              body: Builder(
                builder: (BuildContext context) {
                  return TextButton(
                    onPressed: () async {
                      picked = await ConversationPickerSheet.show(
                        context,
                        mode: mode,
                      );
                    },
                    child: const Text('Open picker'),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open picker'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      return picked;
    }

    testWidgets(
        'lists conversations from the existing provider and '
        'returns the tapped one', (WidgetTester tester) async {
      Conversation? picked;
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            conversationsProvider.overrideWith(_FakeConversationsNotifier.new),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(
              body: Builder(
                builder: (BuildContext context) {
                  return TextButton(
                    onPressed: () async {
                      picked = await ConversationPickerSheet.show(
                        context,
                        mode: ConversationPickerMode.forward,
                      );
                    },
                    child: const Text('Open picker'),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open picker'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Sara'), findsOneWidget);
      expect(find.text('Work group'), findsOneWidget);
      expect(find.text('Family'), findsOneWidget);
      expect(find.text('Forward to…'), findsOneWidget);

      await tester.tap(find.text('Work group'));
      await tester.pump();
      expect(picked?.id, 'c2');
    });

    testWidgets('search filters the list', (WidgetTester tester) async {
      await pumpPicker(tester);
      await tester.enterText(find.byType(TextField), 'sara');
      await tester.pump();
      expect(find.text('Sara'), findsOneWidget);
      expect(find.text('Work group'), findsNothing);
      expect(find.text('Family'), findsNothing);
    });
  });

  group('Forwarded label', () {
    testWidgets('a forwarded message shows the Forwarded label',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: MessageBubble(
              message: _msg('m1', text: 'hello').copyWith(forwarded: true),
              isMine: false,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Forwarded'), findsOneWidget);
      expect(find.text('hello'), findsOneWidget);
    });

    testWidgets('a normal message shows no Forwarded label',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: MessageBubble(
              message: _msg('m1', text: 'hello'),
              isMine: false,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Forwarded'), findsNothing);
    });
  });
}
