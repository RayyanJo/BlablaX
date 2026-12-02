import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import '../../data/models/message.dart';
import '../../data/repositories/chat_repository.dart';

// TODO: replace this local Dio with the shared core ApiClient Dio once it
// lands (see auth_provider.dart). The base URL is the local NestJS dev
// server; configure it via --dart-define BLABLAX_API_URL. The shared client
// must attach the stored access token as `Authorization: Bearer <token>`.
final _chatDioProvider = Provider<Dio>((ref) {
  return Dio(
    BaseOptions(
      baseUrl: const String.fromEnvironment(
        'BLABLAX_API_URL',
        defaultValue: 'http://localhost:3000',
      ),
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      headers: <String, String>{'Content-Type': 'application/json'},
    ),
  );
});

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepositoryImpl(ref.watch(_chatDioProvider));
});

/// Loads the conversation list. No fake data: an empty list from the
/// backend renders as the empty state in [ConversationListScreen].
final conversationsProvider =
    AsyncNotifierProvider<ConversationsNotifier, List<Conversation>>(
  ConversationsNotifier.new,
);

class ConversationsNotifier extends AsyncNotifier<List<Conversation>> {
  @override
  Future<List<Conversation>> build() async {
    final ChatRepository repository = ref.watch(chatRepositoryProvider);
    return repository.getConversations();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(chatRepositoryProvider).getConversations(),
    );
  }

  /// Updates the preview/last-message of one conversation in place after a
  /// message is sent, without refetching the whole list.
  void updateLastMessage(String conversationId, Message message) {
    final List<Conversation>? current = state.valueOrNull;
    if (current == null) return;
    state = AsyncValue.data(
      current
          .map(
            (Conversation c) => c.id == conversationId
                ? c.copyWith(lastMessage: message, updatedAt: message.createdAt)
                : c,
          )
          .toList(),
    );
  }
}

/// Messages for one conversation, newest last. The notifier keeps its own
/// list so [ChatNotifier.sendMessage] can insert optimistically.
final messagesProvider = AsyncNotifierProvider.family<ChatNotifier,
    List<Message>, String>(ChatNotifier.new);

class ChatNotifier extends FamilyAsyncNotifier<List<Message>, String> {
  @override
  Future<List<Message>> build(String conversationId) async {
    final ChatRepository repository = ref.watch(chatRepositoryProvider);
    return repository.getMessages(conversationId);
  }

  String get _conversationId => arg;

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(chatRepositoryProvider).getMessages(_conversationId),
    );
  }

  /// Sends a text message with an optimistic local insert: the message
  /// appears immediately with status [MessageStatus.sending], then flips to
  /// the server-confirmed message on success or [MessageStatus.failed] on
  /// error (the UI offers retry). No socket ack exists yet.
  /// TODO: confirm delivery via the realtime socket ack and update the
  /// status to delivered/read from socket events instead of the REST
  /// response alone.
  Future<void> sendText(
    String text, {
    String? replyToId,
    String senderId = '',
  }) async {
    final String trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final ChatRepository repository = ref.read(chatRepositoryProvider);
    final String localId =
        'local-${DateTime.now().microsecondsSinceEpoch}';
    final Message optimistic = Message(
      id: localId,
      conversationId: _conversationId,
      // The caller (ChatScreen) passes the signed-in user's id from
      // authProvider so the optimistic bubble renders as mine.
      senderId: senderId,
      type: MessageType.text,
      text: trimmed,
      createdAt: DateTime.now(),
      status: MessageStatus.sending,
      replyToId: replyToId,
    );
    final List<Message> current = state.valueOrNull ?? <Message>[];
    state = AsyncValue.data(<Message>[...current, optimistic]);
    try {
      final Message sent = await repository.sendMessage(
        conversationId: _conversationId,
        type: MessageType.text,
        text: trimmed,
        replyToId: replyToId,
      );
      final List<Message> updated = (state.valueOrNull ?? <Message>[])
          .map((Message m) => m.id == localId ? sent : m)
          .toList();
      state = AsyncValue.data(updated);
      ref
          .read(conversationsProvider.notifier)
          .updateLastMessage(_conversationId, sent);
    } on AppException {
      final List<Message> updated = (state.valueOrNull ?? <Message>[])
          .map(
            (Message m) => m.id == localId
                ? m.copyWith(status: MessageStatus.failed)
                : m,
          )
          .toList();
      state = AsyncValue.data(updated);
      rethrow;
    }
  }

  /// Sends a voice note recorded on this device (Council proposal 3).
  ///
  /// The audio file lives on the sender's device ([filePath] is a local
  /// path) and is sent as the message's `mediaId`; the server stores the
  /// reference, so playback works on this device. Cross-device playback
  /// needs the S3 media-upload flow (`uploadMedia`), which is still a
  /// TODO — the message is NOT presented as uploaded anywhere. The
  /// optimistic bubble keeps the local path and duration even after the
  /// server confirms, because the server round-trip does not return them.
  Future<void> sendVoice({
    required String filePath,
    required int durationSeconds,
    String senderId = '',
  }) async {
    if (durationSeconds < 1) return;
    final ChatRepository repository = ref.read(chatRepositoryProvider);
    final String localId =
        'local-${DateTime.now().microsecondsSinceEpoch}';
    final Message optimistic = Message(
      id: localId,
      conversationId: _conversationId,
      senderId: senderId,
      type: MessageType.voice,
      mediaUrl: filePath,
      durationSeconds: durationSeconds,
      createdAt: DateTime.now(),
      status: MessageStatus.sending,
    );
    final List<Message> current = state.valueOrNull ?? <Message>[];
    state = AsyncValue.data(<Message>[...current, optimistic]);
    try {
      final Message sent = await repository.sendMessage(
        conversationId: _conversationId,
        type: MessageType.voice,
        mediaId: filePath,
      );
      final List<Message> updated = (state.valueOrNull ?? <Message>[])
          .map(
            (Message m) => m.id == localId
                ? sent.copyWith(
                    mediaUrl: filePath,
                    durationSeconds: durationSeconds,
                  )
                : m,
          )
          .toList();
      state = AsyncValue.data(updated);
      ref
          .read(conversationsProvider.notifier)
          .updateLastMessage(_conversationId, sent);
    } on AppException {
      final List<Message> updated = (state.valueOrNull ?? <Message>[])
          .map(
            (Message m) => m.id == localId
                ? m.copyWith(status: MessageStatus.failed)
                : m,
          )
          .toList();
      state = AsyncValue.data(updated);
      rethrow;
    }
  }

  /// Retries a failed optimistic message by re-sending its text and
  /// replacing the failed entry with the server-confirmed one.
  /// TODO: retry currently re-sends as a new message (the backend has no
  /// client-message-id / idempotency key yet); confirm with the backend
  /// spec whether retries can be deduplicated.
  Future<void> retryMessage(Message failed) async {
    if (failed.status != MessageStatus.failed) return;
    final List<Message> current = state.valueOrNull ?? <Message>[];
    state = AsyncValue.data(
      current.where((Message m) => m.id != failed.id).toList(),
    );
    await sendText(
      failed.text ?? '',
      replyToId: failed.replyToId,
      senderId: failed.senderId,
    );
  }

  Future<void> markLastRead() async {
    final List<Message> current = state.valueOrNull ?? <Message>[];
    if (current.isEmpty) return;
    final Message last = current.last;
    try {
      await ref.read(chatRepositoryProvider).markRead(
            conversationId: _conversationId,
            messageId: last.id,
          );
    } on AppException {
      // Read receipts are best-effort; a failure must not break the chat.
    }
  }
}

/// User ids currently typing in a conversation, keyed by conversation id.
/// TODO: wire this to the realtime socket typing events; it is currently
/// only set locally and never populated from the server.
final typingUsersProvider =
    StateProvider.family<Set<String>, String>((ref, String conversationId) {
  return <String>{};
});

/// Display names of users typing in a conversation, for [TypingIndicator].
/// TODO: resolve user ids to display names via the users endpoint; this
/// provider currently mirrors [typingUsersProvider] ids as names.
final typingNamesProvider =
    Provider.family<List<String>, String>((ref, String conversationId) {
  return ref.watch(typingUsersProvider(conversationId)).toList();
});
