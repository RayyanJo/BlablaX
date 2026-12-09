import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/data/models/starred_message.dart';
import 'package:blablax/features/chat/data/repositories/chat_repository.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';

/// Regression tests for bug 50: once a conversation passed 50
/// messages, the newest ones vanished on reload, because the app
/// fetched the oldest 50 and assumed they were the latest.
///
/// The new contract (backend half done in parallel): the initial
/// `GET .../messages?limit=50` returns the LATEST 50 in
/// chronological order, and `before=<oldest loaded id>` returns the
/// page before it. These tests drive [ChatNotifier] against a fake
/// repository that honours that contract, plus one that ignores the
/// cursor (old backend) to prove the app degrades safely instead of
/// duplicating or looping.

List<Message> _messages(int count) => List<Message>.generate(
      count,
      (int i) => Message(
        id: 'm${i + 1}',
        conversationId: 'c1',
        senderId: 'u1',
        type: MessageType.text,
        text: 'message ${i + 1}',
        createdAt: DateTime(2026, 12, 3, 19, 0)
            .add(Duration(minutes: i)),
      ),
    );

/// Fake honouring the new pagination contract.
class _PaginatingRepository implements ChatRepository {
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

  _PaginatingRepository(this.all);

  final List<Message> all; // chronological, oldest first
  final List<String?> befores = <String?>[];

  @override
  Future<List<Message>> getMessages(
    String conversationId, {
    String? before,
    int limit = 50,
  }) async {
    befores.add(before);
    final List<Message> window = before == null
        ? all
        : all
            .where(
              (Message m) =>
                  m.createdAt.isBefore(
                    all
                        .firstWhere((Message x) => x.id == before)
                        .createdAt,
                  ),
            )
            .toList();
    final List<Message> page = window.length <= limit
        ? window
        : window.sublist(window.length - limit);
    return List<Message>.of(page);
  }

  @override
  Future<List<Conversation>> getConversations() =>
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
  @override
  Future<String> getMediaUrl(String mediaId) => throw UnimplementedError();

  @override
  Future<Conversation> setGroupAvatar({
    required String conversationId,
    required String mediaId,
  }) =>
      throw UnimplementedError();
  @override
  Future<Message> sendMessage({
    required String conversationId,
    required MessageType type,
    String? text,
    String? mediaId,
    String? replyToId,
  }) =>
      throw UnimplementedError();
}

/// Fake ignoring the cursor (old backend behaviour): every call
/// returns the latest page regardless of `before`.
class _NoCursorRepository extends _PaginatingRepository {
  _NoCursorRepository(super.all);

  @override
  Future<List<Message>> getMessages(
    String conversationId, {
    String? before,
    int limit = 50,
  }) async {
    befores.add(before);
    final List<Message> page =
        all.length <= limit ? all : all.sublist(all.length - limit);
    return List<Message>.of(page);
  }
}

void main() {
  test('initial load is the latest 50 and scroll-up fetches the rest',
      () async {
    final _PaginatingRepository repository =
        _PaginatingRepository(_messages(54));
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        chatRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);

    // The Test group case: 54 messages, newest 19:57/19:58/19:59
    // texts must be visible on reload, with no socket help.
    final List<Message> initial =
        await container.read(messagesProvider('c1').future);
    expect(initial.length, 50);
    expect(initial.first.id, 'm5');
    expect(initial.last.id, 'm54');
    expect(initial.last.text, 'message 54');
    expect(
      container.read(messagesProvider('c1').notifier).hasMoreOlder,
      isTrue,
    );
    expect(repository.befores, <String?>[null]);

    await container
        .read(messagesProvider('c1').notifier)
        .loadOlderMessages();
    final List<Message> all =
        container.read(messagesProvider('c1')).valueOrNull!;
    expect(all.length, 54);
    expect(all.first.id, 'm1');
    expect(all.last.id, 'm54');
    // No duplicates, chronological order kept.
    expect(all.map((Message m) => m.id).toSet().length, 54);
    for (int i = 0; i < all.length - 1; i++) {
      expect(
        all[i].createdAt.isBefore(all[i + 1].createdAt),
        isTrue,
      );
    }
    // The older page was fetched with the oldest loaded id as cursor.
    expect(repository.befores.last, 'm5');

    // History exhausted: a further load adds nothing and stops paging.
    await container
        .read(messagesProvider('c1').notifier)
        .loadOlderMessages();
    expect(
      container.read(messagesProvider('c1')).valueOrNull!.length,
      54,
    );
    expect(
      container.read(messagesProvider('c1').notifier).hasMoreOlder,
      isFalse,
    );
  });

  test('a short conversation has no older page to load', () async {
    final _PaginatingRepository repository =
        _PaginatingRepository(_messages(12));
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        chatRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);

    final List<Message> initial =
        await container.read(messagesProvider('c1').future);
    expect(initial.length, 12);
    expect(
      container.read(messagesProvider('c1').notifier).hasMoreOlder,
      isFalse,
    );
    await container
        .read(messagesProvider('c1').notifier)
        .loadOlderMessages();
    expect(
      container.read(messagesProvider('c1')).valueOrNull!.length,
      12,
    );
  });

  test('a server ignoring the cursor adds nothing and stops paging',
      () async {
    final _NoCursorRepository repository =
        _NoCursorRepository(_messages(54));
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        chatRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);

    await container.read(messagesProvider('c1').future);
    await container
        .read(messagesProvider('c1').notifier)
        .loadOlderMessages();
    final List<Message> after =
        container.read(messagesProvider('c1')).valueOrNull!;
    expect(after.length, 50);
    expect(after.map((Message m) => m.id).toSet().length, 50);
    expect(
      container.read(messagesProvider('c1').notifier).hasMoreOlder,
      isFalse,
    );
  });
}
