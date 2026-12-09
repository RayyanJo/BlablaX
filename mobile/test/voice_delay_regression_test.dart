import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/data/models/starred_message.dart';
import 'package:blablax/features/chat/data/repositories/chat_repository.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/media/data/media_uploader.dart';
import 'package:blablax/features/media/presentation/providers/media_providers.dart';
import 'package:blablax/features/settings/data/sound_service.dart';

class _NoopPlayer implements SoundPlayer {
  @override
  Future<void> play(String asset) async {}
}

/// Uploader whose PUT never finishes until the test completes it:
/// stands in for a slow presign → PUT → complete upload of a long
/// voice note on a slow connection.
class _SlowUploader extends MediaUploader {
  _SlowUploader() : super(Dio());

  final Completer<MediaUploadResult> uploadCompleter =
      Completer<MediaUploadResult>();

  @override
  Future<MediaUploadResult> uploadFile(
    File file, {
    String? filename,
    String? contentType,
    bool compressImage = true,
    void Function(int sent, int total)? onProgress,
  }) =>
      uploadCompleter.future;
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

  /// What the server currently returns for this conversation.
  List<Message> serverMessages = const <Message>[];

  /// When set, sendMessage waits for it: stands in for a slow REST
  /// round-trip so a text send stays in flight across a poll tick.
  Completer<void>? sendGate;

  @override
  Future<List<Conversation>> getConversations() async =>
      const <Conversation>[];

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
      serverMessages;

  @override
  Future<Message> sendMessage({
    required String conversationId,
    required MessageType type,
    String? text,
    String? mediaId,
    String? replyToId,
  }) async {
    await sendGate?.future;
    final Message sent = Message(
      id: 'm-server-1',
      conversationId: conversationId,
      senderId: 'u1',
      type: type,
      text: text,
      mediaId: mediaId,
      mediaUrl: 'https://cdn.example.com/$mediaId.ogg',
      createdAt: DateTime(2026, 12, 9, 20, 22),
    );
    serverMessages = <Message>[sent];
    return sent;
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
  Future<List<Conversation>> listArchived() async => const <Conversation>[];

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
      'https://cdn.example.com/$mediaId.ogg';

  @override
  Future<Conversation> setGroupAvatar({
    required String conversationId,
    required String mediaId,
  }) =>
      throw UnimplementedError();
}

void main() {
  group('voice delay: poll refresh vs in-flight optimistic send', () {
    late _FakeChatRepository repository;
    late _SlowUploader uploader;
    late ProviderContainer container;

    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      repository = _FakeChatRepository();
      uploader = _SlowUploader();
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

    List<Message> currentState() =>
        container.read(messagesProvider('c1')).valueOrNull!;

    test('a poll tick mid-upload must NOT drop the optimistic voice '
        'bubble, and the send confirm must still land it', () async {
      final ChatNotifier n = await notifier();

      // Start sending a 45 s voice note; the upload never finishes
      // until the test completes it. The optimistic bubble is already
      // in the list (sendVoice inserts it before the upload await).
      final Future<void> sendFuture = n.sendVoice(
        filePath: '/tmp/blablax_voice_regression.m4a',
        durationSeconds: 45,
        senderId: 'u1',
      );
      expect(currentState().length, 1);
      expect(currentState().single.type, MessageType.voice);
      expect(currentState().single.status, MessageStatus.sending);

      // A polling-fallback tick fires while the upload is in flight:
      // the server has no message yet, so a wholesale replace would
      // wipe the optimistic bubble.
      await n.refreshSilently();
      expect(
        currentState().length,
        1,
        reason: 'refreshSilently must preserve the in-flight voice note',
      );
      expect(currentState().single.status, MessageStatus.sending);

      // The upload + send now complete: the confirm replaces the
      // optimistic bubble by its local id, so it must still be there
      // to be replaced — exactly one message, with the server id.
      uploader.uploadCompleter.complete(
        const MediaUploadResult(
          mediaId: 'media-voice-1',
          contentType: 'application/octet-stream',
        ),
      );
      await sendFuture;
      expect(currentState().length, 1);
      expect(currentState().single.id, 'm-server-1');
      expect(currentState().single.type, MessageType.voice);
      expect(currentState().single.status, MessageStatus.sent);
      expect(currentState().single.durationSeconds, 45);
    });

    test('a poll tick mid-send must NOT drop an in-flight text message '
        'either (same wholesale-replace hazard)', () async {
      final ChatNotifier n = await notifier();
      repository.sendGate = Completer<void>();

      final Future<void> sendFuture = n.sendText('hello', senderId: 'u1');
      expect(currentState().length, 1);
      expect(currentState().single.status, MessageStatus.sending);

      await n.refreshSilently();
      expect(
        currentState().length,
        1,
        reason: 'refreshSilently must preserve the in-flight text message',
      );

      repository.sendGate!.complete();
      await sendFuture;
      expect(currentState().length, 1);
      expect(currentState().single.id, 'm-server-1');
    });
  });
}
