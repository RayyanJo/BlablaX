import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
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

/// Fake uploader: records uploads, returns a canned media id, and can
/// be made to fail to exercise the failed-bubble path.
class _FakeUploader extends MediaUploader {
  _FakeUploader() : super(Dio());

  final List<String> uploadedPaths = <String>[];
  final List<bool> compressImageFlags = <bool>[];
  bool failUpload = false;

  @override
  Future<MediaUploadResult> uploadFile(
    File file, {
    String? filename,
    String? contentType,
    bool compressImage = true,
    void Function(int sent, int total)? onProgress,
  }) async {
    uploadedPaths.add(file.path);
    compressImageFlags.add(compressImage);
    if (failUpload) {
      throw const AppException('Upload failed. Please try again.');
    }
    return const MediaUploadResult(
      mediaId: 'media-uploaded',
      contentType: 'image/jpeg',
    );
  }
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
  final List<String?> sentMediaIds = <String?>[];
  final List<String?> sentTexts = <String?>[];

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
    sentTexts.add(text);
    return Message(
      id: 'm-sent-${sentTypes.length}',
      conversationId: conversationId,
      senderId: 'u1',
      type: type,
      text: text,
      mediaId: mediaId,
      mediaUrl: 'https://cdn.example.com/$mediaId.jpg',
      createdAt: DateTime(2026, 12, 4, 10, 0),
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
      'https://cdn.example.com/$mediaId.jpg';

  @override
  Future<Conversation> setGroupAvatar({
    required String conversationId,
    required String mediaId,
  }) =>
      throw UnimplementedError();
}

void main() {
  group('ChatNotifier.sendMedia / sendVoice (batch B)', () {
    late _FakeChatRepository repository;
    late _FakeUploader uploader;
    late ProviderContainer container;

    setUp(() {
      // Retry of a failed media send re-reads the persisted quality
      // default; no default stored here, so retries compress.
      SharedPreferences.setMockInitialValues(<String, Object>{});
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

    Future<File> tempFile(String name, List<int> bytes) async {
      final File file = File('${Directory.systemTemp.path}/$name');
      await file.writeAsBytes(bytes);
      addTearDown(() async {
        if (await file.exists()) await file.delete();
      });
      return file;
    }

    test('sendMedia uploads then sends an image with caption + media id',
        () async {
      final ChatNotifier n = await notifier();
      final File file = await tempFile('blablax_send.jpg', <int>[1, 2, 3]);

      await n.sendMedia(
        file: file,
        type: MessageType.image,
        caption: 'sunset',
        senderId: 'u1',
      );

      expect(uploader.uploadedPaths, <String>[file.path]);
      expect(repository.sentTypes, <MessageType>[MessageType.image]);
      expect(repository.sentMediaIds, <String?>['media-uploaded']);
      expect(repository.sentTexts, <String?>['sunset']);
      final List<Message> state =
          container.read(messagesProvider('c1')).valueOrNull!;
      expect(state.length, 1);
      final Message sent = state.single;
      expect(sent.type, MessageType.image);
      expect(sent.status, MessageStatus.sent);
      expect(sent.mediaId, 'media-uploaded');
      // The sender keeps the local path for instant rendering.
      expect(sent.mediaUrl, file.path);
    });

    test('sendMedia sends a video message', () async {
      final ChatNotifier n = await notifier();
      final File file = await tempFile('blablax_send.mp4', <int>[1, 2, 3]);

      await n.sendMedia(
        file: file,
        type: MessageType.video,
        senderId: 'u1',
      );

      expect(repository.sentTypes, <MessageType>[MessageType.video]);
      expect(repository.sentMediaIds, <String?>['media-uploaded']);
    });

    test('sendMedia compresses by default (original quality NOT chosen)',
        () async {
      final ChatNotifier n = await notifier();
      final File file = await tempFile('blablax_send3.jpg', <int>[1, 2, 3]);

      await n.sendMedia(
        file: file,
        type: MessageType.image,
        senderId: 'u1',
      );

      expect(uploader.compressImageFlags, <bool>[true]);
    });

    test('sendMedia with compressImage:false skips compression '
        '(Original quality)', () async {
      final ChatNotifier n = await notifier();
      final File file = await tempFile('blablax_send4.jpg', <int>[1, 2, 3]);

      await n.sendMedia(
        file: file,
        type: MessageType.image,
        senderId: 'u1',
        compressImage: false,
      );

      expect(uploader.compressImageFlags, <bool>[false]);
      expect(repository.sentMediaIds, <String?>['media-uploaded']);
    });

    test('sendMedia upload failure marks the bubble failed and rethrows',
        () async {
      final ChatNotifier n = await notifier();
      final File file = await tempFile('blablax_send2.jpg', <int>[1, 2, 3]);
      uploader.failUpload = true;

      await expectLater(
        n.sendMedia(file: file, type: MessageType.image, senderId: 'u1'),
        throwsA(isA<AppException>()),
      );

      expect(repository.sentTypes, isEmpty);
      final List<Message> state =
          container.read(messagesProvider('c1')).valueOrNull!;
      expect(state.length, 1);
      expect(state.single.status, MessageStatus.failed);
    });

    test('sendVoice uploads the audio and sends the media id, '
        'never the local path', () async {
      final ChatNotifier n = await notifier();
      final File file = await tempFile('blablax_voice.m4a', <int>[9, 9, 9]);

      await n.sendVoice(
        filePath: file.path,
        durationSeconds: 5,
        senderId: 'u1',
      );

      expect(uploader.uploadedPaths, <String>[file.path]);
      expect(repository.sentTypes, <MessageType>[MessageType.voice]);
      expect(repository.sentMediaIds, <String?>['media-uploaded']);
      final List<Message> state =
          container.read(messagesProvider('c1')).valueOrNull!;
      expect(state.single.mediaUrl, file.path);
      expect(state.single.durationSeconds, 5);
    });

    test('retryMessage re-sends a failed image from its local file',
        () async {
      final ChatNotifier n = await notifier();
      final File file = await tempFile('blablax_retry.jpg', <int>[1, 2, 3]);
      uploader.failUpload = true;
      await expectLater(
        n.sendMedia(file: file, type: MessageType.image, senderId: 'u1'),
        throwsA(isA<AppException>()),
      );
      expect(
        container.read(messagesProvider('c1')).valueOrNull!.single.status,
        MessageStatus.failed,
      );

      uploader.failUpload = false;
      final Message failed =
          container.read(messagesProvider('c1')).valueOrNull!.single;
      await n.retryMessage(failed);

      expect(repository.sentTypes,
          <MessageType>[MessageType.image]);
      final List<Message> state =
          container.read(messagesProvider('c1')).valueOrNull!;
      expect(state.single.status, MessageStatus.sent);
    });
  });
}
