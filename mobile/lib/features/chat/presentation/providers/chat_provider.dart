import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/network/live_dio.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/contacts/data/models/public_profile.dart';
import 'package:blablax/features/media/data/image_quality.dart';
import 'package:blablax/features/media/data/media_uploader.dart';
import 'package:blablax/features/media/presentation/providers/media_providers.dart';
import 'package:blablax/features/settings/data/block_repository.dart';
import 'package:blablax/features/settings/data/sound_service.dart';
import '../../data/models/message.dart';
import '../../data/repositories/chat_repository.dart';

// Shared live-backend Dio (see core/network/live_dio.dart): base URL from
// --dart-define BLABLAX_API_URL (with the /api/v1 prefix) and the stored
// access token attached as `Authorization: Bearer <token>`.
final _chatDioProvider = Provider<Dio>((ref) {
  return buildLiveDio();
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

/// Pinned conversation ids (fix round, item 19): pinned chats sort
/// above the rest (see [sortConversationsForList]). Persisted locally
/// — there is no backend pin endpoint — so a pin survives restarts on
/// this device. The notifier loads the set in [ConversationsNotifier.build]
/// and [ConversationsNotifier.togglePin] keeps it in sync.
final pinnedConversationIdsProvider =
    StateProvider<Set<String>>((ref) => <String>{});

/// Local pin store (SharedPreferences). Same pattern as
/// [BlockedIdsStore]: ids only, no conversation content.
class PinnedConversationsStore {
  static const String prefsKey = 'blablax_pinned_conversation_ids';

  static Future<Set<String>> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(prefsKey) ?? <String>[]).toSet();
  }

  static Future<void> save(Set<String> ids) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(prefsKey, ids.toList());
  }
}

/// Conversation-list order (fix round, item 7): pinned conversations
/// first (by last activity among themselves), then everyone else by
/// last-message time, newest first. Pure, so it is unit-testable
/// without pumping the list screen. Every place that sets the list
/// state ([ConversationsNotifier.build]/[refresh]/[refreshSilently]/
/// [updateLastMessage]) sorts through here — a new incoming message
/// bumps its conversation to the top instead of only sorting on fetch.
List<Conversation> sortConversationsForList(
  List<Conversation> conversations, {
  Set<String> pinnedIds = const <String>{},
}) {
  final List<Conversation> sorted = List<Conversation>.of(conversations);
  sorted.sort((Conversation a, Conversation b) {
    final bool aPinned = pinnedIds.contains(a.id);
    final bool bPinned = pinnedIds.contains(b.id);
    if (aPinned != bPinned) return aPinned ? -1 : 1;
    return b.updatedAt.compareTo(a.updatedAt);
  });
  return sorted;
}

class ConversationsNotifier extends AsyncNotifier<List<Conversation>> {
  /// Resolved DM display names by user id (fix round, item 6): the
  /// backend sends no title for a DM and no display names at all, so
  /// the notifier resolves the other participant via
  /// `GET /users/:id/public` once and caches it — a refresh never
  /// re-fetches a name it already knows.
  final Map<String, PublicProfile> _resolvedProfiles =
      <String, PublicProfile>{};

  @override
  Future<List<Conversation>> build() async {
    ref.read(pinnedConversationIdsProvider.notifier).state =
        await PinnedConversationsStore.load();
    final ChatRepository repository = ref.watch(chatRepositoryProvider);
    final List<Conversation> conversations =
        await repository.getConversations();
    return _sorted(await _withResolvedTitles(conversations));
  }

  /// The pinned ids currently in effect (for [sortConversationsForList]).
  Set<String> get _pinnedIds => ref.read(pinnedConversationIdsProvider);

  List<Conversation> _sorted(List<Conversation> conversations) =>
      sortConversationsForList(conversations, pinnedIds: _pinnedIds);

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () async => _sorted(
        await _withResolvedTitles(
          await ref.read(chatRepositoryProvider).getConversations(),
        ),
      ),
    );
  }

  /// Silent refresh for the realtime polling fallback (item 6): same
  /// fetch as [refresh] but without the loading state — a poll every
  /// ~5 s must never flash skeletons — and failures are swallowed so
  /// a dead server leaves the last good list on screen instead of an
  /// error state.
  Future<void> refreshSilently() async {
    try {
      final List<Conversation> fresh = _sorted(
        await _withResolvedTitles(
          await ref.read(chatRepositoryProvider).getConversations(),
        ),
      );
      state = AsyncValue.data(fresh);
    } catch (_) {
      // Best-effort: keep the last good list; the next poll retries.
    }
  }

  /// Resolves list titles (fix round, item 6): a DM whose backend
  /// title is empty gets the other participant's display name (and
  /// avatar when the conversation has none) from `GET /users/:id/public`.
  /// Groups keep their own title. A profile that cannot be fetched
  /// (offline, unknown user) leaves the title empty — the list screen
  /// falls back to a generic label instead of a wrong name. Fetches run
  /// in parallel and only for DMs that still need a name.
  Future<List<Conversation>> _withResolvedTitles(
    List<Conversation> conversations,
  ) async {
    final String selfId = ref.read(authProvider).user?.id ?? '';
    final List<Future<Conversation>> pending = conversations.map(
      (Conversation c) async {
        if (c.title.isNotEmpty) return c;
        final String? otherId = c.otherParticipantId(selfId);
        if (otherId == null) return c;
        final PublicProfile? profile = await _resolveProfile(otherId);
        if (profile == null || profile.displayName.isEmpty) return c;
        return c.copyWith(
          title: profile.displayName,
          avatarUrl: c.avatarUrl ?? profile.avatarUrl,
        );
      },
    ).toList();
    return Future.wait(pending);
  }

  Future<PublicProfile?> _resolveProfile(String userId) async {
    final PublicProfile? cached = _resolvedProfiles[userId];
    if (cached != null) return cached;
    try {
      final Response<Map<String, dynamic>> res =
          await ref.read(_chatDioProvider).get<Map<String, dynamic>>(
                '/users/$userId/public',
              );
      final PublicProfile profile =
          PublicProfile.fromJson(res.data ?? <String, dynamic>{});
      _resolvedProfiles[userId] = profile;
      return profile;
    } catch (_) {
      // Best-effort: an unresolvable name leaves the title empty.
      return null;
    }
  }

  /// Sets the disappearing-messages timer for one conversation
  /// (`PATCH /conversations/:cid/disappearing`) and updates the cached
  /// conversation in place. `null` turns the timer off.
  Future<void> setDisappearing(String conversationId, int? seconds) async {
    final Conversation updated = await ref
        .read(chatRepositoryProvider)
        .setDisappearing(conversationId: conversationId, seconds: seconds);
    final List<Conversation>? current = state.valueOrNull;
    if (current == null) return;
    state = AsyncValue.data(
      current
          .map(
            (Conversation c) => c.id == conversationId
                ? c.copyWithDisappearing(updated.disappearingSeconds)
                : c,
          )
          .toList(),
    );
  }

  /// Archives or unarchives one conversation (`PATCH
  /// /conversations/:cid/archive`). An archived conversation is
  /// removed from this (main) list immediately — the backend excludes
  /// archived conversations from `GET /conversations` anyway, so the
  /// list never shows one. On failure the list is refreshed to restore
  /// it and the error rethrown for the UI to report.
  Future<void> setArchived(String conversationId, bool archived) async {
    final List<Conversation>? current = state.valueOrNull;
    await ref.read(chatRepositoryProvider).setArchived(
          conversationId: conversationId,
          archived: archived,
        );
    if (archived) {
      if (current == null) return;
      state = AsyncValue.data(
        current.where((Conversation c) => c.id != conversationId).toList(),
      );
    } else {
      // Unarchived from the Archived screen: the conversation belongs
      // in the main list again — refetch so its preview/time are fresh.
      await refresh();
    }
    // The archived list (if open) needs the change too.
    ref.invalidate(archivedConversationsProvider);
  }

  /// Updates the preview/last-message of one conversation in place after a
  /// message is sent, without refetching the whole list. Re-sorts (fix
  /// round, item 7): a conversation with a new message jumps to the top
  /// — the old in-place update kept it where it was until the next fetch.
  void updateLastMessage(String conversationId, Message message) {
    final List<Conversation>? current = state.valueOrNull;
    if (current == null) return;
    state = AsyncValue.data(
      _sorted(
        current
            .map(
              (Conversation c) => c.id == conversationId
                  ? c.copyWith(
                      lastMessage: message, updatedAt: message.createdAt)
                  : c,
            )
            .toList(),
      ),
    );
  }

  /// Pins or unpins a conversation (fix round, item 19). Local-only:
  /// there is no backend pin endpoint, so the pin lives in
  /// SharedPreferences on this device and the list sorts pinned chats
  /// first (see [sortConversationsForList]). The list re-sorts at once.
  Future<void> togglePin(String conversationId) async {
    final Set<String> pinned = Set<String>.of(_pinnedIds);
    if (pinned.contains(conversationId)) {
      pinned.remove(conversationId);
    } else {
      pinned.add(conversationId);
    }
    ref.read(pinnedConversationIdsProvider.notifier).state = pinned;
    await PinnedConversationsStore.save(pinned);
    final List<Conversation>? current = state.valueOrNull;
    if (current == null) return;
    state = AsyncValue.data(_sorted(current));
  }

  /// Mutes / unmutes a conversation for the caller only (fix round 3,
  /// Instinct finding 2): `PATCH /conversations/:id/mute` via the
  /// repository, and the list state updates from the server-confirmed
  /// flag — the mute is persisted server-side (migration 012) and
  /// restored from the `muted` field on every list fetch, so it is
  /// never local-only. On failure the row keeps its old state and the
  /// error is rethrown.
  Future<void> setMuted(String conversationId, bool muted) async {
    final bool confirmed = await ref
        .read(chatRepositoryProvider)
        .setMuted(conversationId: conversationId, muted: muted);
    final List<Conversation>? current = state.valueOrNull;
    if (current == null) return;
    state = AsyncValue.data(
      current
          .map(
            (Conversation c) => c.id == conversationId
                ? c.copyWith(isMuted: confirmed)
                : c,
          )
          .toList(),
    );
  }

  /// Removes a conversation from this device's list (fix round,
  /// item 19 — "delete conversation"). There is NO backend endpoint
  /// to delete a conversation, so this uses the leave endpoint
  /// (`DELETE /conversations/:id/participants/me`): leaving removes
  /// the conversation from my list; the other participant keeps it.
  /// For a group this is "leave group" (ownership transfers when the
  /// owner leaves, per the backend). Removes the item optimistically;
  /// on failure it comes back via refresh and the error is rethrown.
  Future<void> leaveConversation(String conversationId) async {
    final List<Conversation>? current = state.valueOrNull;
    try {
      await ref.read(_chatDioProvider).delete<void>(
            '/conversations/$conversationId/participants/me',
          );
    } on DioException catch (e) {
      throw AppException(
        e.response?.data is Map<String, dynamic>
            ? ((e.response?.data as Map<String, dynamic>)['message']
                        ?.toString() ??
                    'Could not remove this conversation.')
            : 'Could not remove this conversation.',
      );
    }
    if (current == null) return;
    state = AsyncValue.data(
      current.where((Conversation c) => c.id != conversationId).toList(),
    );
    ref.invalidate(archivedConversationsProvider);
  }

  /// Blocks the other user of a DM (`POST /users/block`, fix round,
  /// item 19). Uses the shared [BlockRepository] so the id is also
  /// recorded in [BlockedIdsStore] for the Blocked users screen. The
  /// conversation stays in the list (WhatsApp behaviour: a blocked
  /// chat remains visible, its messages just cannot be sent — the
  /// backend enforces the block on send).
  Future<void> blockUser(String userId) async {
    try {
      await BlockRepository(ref.read(_chatDioProvider)).blockUser(userId);
      await BlockedIdsStore.recordBlocked(userId);
    } on DioException catch (e) {
      // BlockRepository does not map Dio errors itself: translate to
      // AppException here so the UI can report it honestly.
      final Object? data = e.response?.data;
      final String message = data is Map<String, dynamic>
          ? (data['message']?.toString() ?? 'Could not block this user.')
          : 'Could not block this user.';
      throw AppException(message);
    }
  }
}

/// Archived conversations (`GET /conversations/archived`). Loaded on
/// first watch by the Archived screen (and the chats-list Archived
/// row count); [ArchivedConversationsNotifier.removeLocal] drops a
/// conversation that was just unarchived without a refetch.
final archivedConversationsProvider =
    AsyncNotifierProvider<ArchivedConversationsNotifier, List<Conversation>>(
  ArchivedConversationsNotifier.new,
);

class ArchivedConversationsNotifier extends AsyncNotifier<List<Conversation>> {
  @override
  Future<List<Conversation>> build() async {
    final ChatRepository repository = ref.watch(chatRepositoryProvider);
    return repository.listArchived();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(chatRepositoryProvider).listArchived(),
    );
  }

  void removeLocal(String conversationId) {
    final List<Conversation>? current = state.valueOrNull;
    if (current == null) return;
    state = AsyncValue.data(
      current.where((Conversation c) => c.id != conversationId).toList(),
    );
  }
}

/// Messages for one conversation, newest last. The notifier keeps its own
/// list so [ChatNotifier.sendMessage] can insert optimistically.
final messagesProvider =
    AsyncNotifierProvider.family<ChatNotifier, List<Message>, String>(
        ChatNotifier.new);

class ChatNotifier extends FamilyAsyncNotifier<List<Message>, String> {
  /// Page size for [getMessages]: the backend returns the latest
  /// page of this many messages in chronological order.
  static const int _pageSize = 50;

  /// False once a page came back short (or empty): there is nothing
  /// older to fetch. Reset by [build]/[refresh].
  bool _hasMoreOlder = true;

  /// True while an older page is loading (the screen shows a spinner
  /// at the top of the list). Guarded so a scroll listener cannot
  /// fire overlapping page loads.
  bool _loadingOlder = false;

  bool get hasMoreOlder => _hasMoreOlder;
  bool get isLoadingOlder => _loadingOlder;

  @override
  Future<List<Message>> build(String arg) async {
    final ChatRepository repository = ref.watch(chatRepositoryProvider);
    final List<Message> page = await repository.getMessages(arg);
    _hasMoreOlder = page.length >= _pageSize;
    return _withResolvedMedia(page);
  }

  String get _conversationId => arg;

  /// Resolves `mediaId`-only messages to display URLs
  /// (`GET /media/:id/url`): the server may return a message with a
  /// media id and no `mediaUrl`, and a bare id is not renderable.
  /// Best-effort per message — an unresolvable message keeps its id
  /// and the bubble shows the honest "unavailable" state.
  Future<List<Message>> _withResolvedMedia(List<Message> messages) async {
    return Future.wait(messages.map(_resolveOne));
  }

  Future<Message> _resolveOne(Message message) async {
    if (message.mediaId == null || message.mediaId!.isEmpty) {
      return message;
    }
    final String? url = message.mediaUrl;
    if (url != null &&
        (url.startsWith('http://') || url.startsWith('https://'))) {
      return message;
    }
    // A local path (optimistic upload / voice draft) is already
    // renderable — never resolve it against the server.
    if (url != null && !url.startsWith('http')) return message;
    try {
      final String resolved = await ref
          .read(chatRepositoryProvider)
          .getMediaUrl(message.mediaId!);
      return message.copyWith(mediaUrl: resolved);
    } on AppException {
      return message;
    }
  }

  Future<void> refresh() async {
    _hasMoreOlder = true;
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () async => _withResolvedMedia(
        await ref.read(chatRepositoryProvider).getMessages(_conversationId),
      ),
    );
    final List<Message>? loaded = state.valueOrNull;
    if (loaded != null) _hasMoreOlder = loaded.length >= _pageSize;
  }

  /// Silent refresh for the realtime polling fallback (item 6): same
  /// fetch as [refresh] but without the loading state and without
  /// touching [_hasMoreOlder] — a poll every ~5 s must never flash the
  /// loading spinner or reset pagination. Failures are swallowed so a
  /// dead server leaves the last good messages on screen.
  ///
  /// In-flight optimistic messages (id `local-…`) are preserved across
  /// the replace: the server list can never contain them yet, and a
  /// wholesale replace would drop a bubble that is still uploading —
  /// worst for voice notes, whose presign → PUT → complete upload
  /// keeps the send in flight across several 5 s poll ticks on a slow
  /// connection. Without this the bubble vanishes mid-upload, and the
  /// send confirm afterwards finds no local id to replace, so the
  /// message only reappears on the next poll tick — the "voice message
  /// doesn't show immediately" delay (2026-12-09). The polling
  /// fallback calls this unconditionally (unlike the chat screen's
  /// resume path, which already skips a refresh while a message is
  /// sending), so the guard has to live here. They sort last: they
  /// are the newest messages in the conversation.
  Future<void> refreshSilently() async {
    try {
      final List<Message> fresh = await _withResolvedMedia(
        await ref.read(chatRepositoryProvider).getMessages(_conversationId),
      );
      final List<Message> pending = (state.valueOrNull ?? <Message>[])
          .where((Message m) => m.id.startsWith('local-'))
          .toList();
      state = AsyncValue.data(<Message>[...fresh, ...pending]);
    } catch (_) {
      // Best-effort: keep the last good messages; the next poll retries.
    }
  }

  /// Loads the next older page (bug 50): the initial load only holds
  /// the latest 50 messages, so scrolling up fetches the page before
  /// the oldest loaded message via the `before` cursor. The page is
  /// prepended (chronological order kept); the reversed list anchors
  /// on the newest message, so the scroll position does not jump.
  /// A page that adds nothing — exhausted history, or a server that
  /// ignored the cursor and re-sent the same page — ends pagination
  /// instead of looping. Failures are best-effort: the list stays
  /// as-is and scrolling up retries.
  Future<void> loadOlderMessages() async {
    if (_loadingOlder || !_hasMoreOlder) return;
    final List<Message> current = state.valueOrNull ?? <Message>[];
    if (current.isEmpty) return;
    // The list is chronological (oldest first); optimistic local
    // messages sit at the newest end, so the cursor is the oldest
    // real (server) id.
    final Message? oldest =
        current.where((Message m) => !m.id.startsWith('local-')).firstOrNull;
    if (oldest == null) return;
    _loadingOlder = true;
    // Re-emit so the screen rebuilds and shows the loading spinner.
    state = AsyncValue.data(<Message>[...current]);
    try {
      final List<Message> rawPage = await ref
          .read(chatRepositoryProvider)
          .getMessages(_conversationId, before: oldest.id);
      final List<Message> page = await _withResolvedMedia(rawPage);
      // Merge against the latest list (a realtime message may have
      // arrived while the page was in flight).
      final List<Message> latest = state.valueOrNull ?? current;
      final Set<String> known = latest.map((Message m) => m.id).toSet();
      final List<Message> fresh =
          page.where((Message m) => !known.contains(m.id)).toList()
            ..sort(
              (Message a, Message b) => a.createdAt.compareTo(b.createdAt),
            );
      if (fresh.isEmpty) {
        _hasMoreOlder = false;
      } else {
        if (page.length < _pageSize) _hasMoreOlder = false;
        state = AsyncValue.data(<Message>[...fresh, ...latest]);
      }
    } on AppException {
      // Best-effort: keep the current list; scroll up retries.
    } finally {
      _loadingOlder = false;
      // Re-emit so the loading spinner clears even on failure.
      final List<Message> now = state.valueOrNull ?? <Message>[];
      state = AsyncValue.data(<Message>[...now]);
    }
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
    bool forwarded = false,
  }) async {
    final String trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final ChatRepository repository = ref.read(chatRepositoryProvider);
    final String localId = 'local-${DateTime.now().microsecondsSinceEpoch}';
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
      forwarded: forwarded,
    );
    final List<Message> current = state.valueOrNull ?? <Message>[];
    state = AsyncValue.data(<Message>[...current, optimistic]);
    // Send swoosh on TAP (fix round): fires as soon as the optimistic
    // message is added, before the server await — a slow confirm used
    // to play the swoosh late, after the user had backgrounded the app.
    // Best-effort inside the service (foreground gate lives there).
    unawaited(ref.read(soundServiceProvider).playSend());
    try {
      final Message sent = await repository.sendMessage(
        conversationId: _conversationId,
        type: MessageType.text,
        text: trimmed,
        replyToId: replyToId,
      );
      final List<Message> updated = (state.valueOrNull ?? <Message>[])
          .map(
            (Message m) => m.id == localId
                // The server echoes no forwarded flag: keep the
                // optimistic one on the confirmed message.
                ? sent.copyWith(forwarded: forwarded ? true : null)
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
            (Message m) =>
                m.id == localId ? m.copyWith(status: MessageStatus.failed) : m,
          )
          .toList();
      state = AsyncValue.data(updated);
      rethrow;
    }
  }

  /// Private @AI answer for a GROUP conversation (fix round,
  /// item 17): `POST /conversations/:id/ask-ai` `{prompt}` returns
  /// `{reply, citations}` and persists NO messages — the caller shows
  /// the Q&A locally only, on the asker's device. A 404 means the
  /// backend has not shipped the endpoint yet (Stream D): it surfaces
  /// as an [AppException] with code `ask_ai_unavailable`, never as a
  /// fake answer. DMs and the AI chat keep the normal mention flow
  /// and never call this.
  Future<PrivateAiAnswer> askAiPrivate(String prompt) async {
    final String trimmed = prompt.trim();
    if (trimmed.isEmpty) {
      throw const AppException('Ask a question first.');
    }
    try {
      final Response<Map<String, dynamic>> res =
          await ref.read(_chatDioProvider).post<Map<String, dynamic>>(
                '/conversations/$_conversationId/ask-ai',
                data: <String, dynamic>{'prompt': trimmed},
              );
      final Map<String, dynamic> data = res.data ?? <String, dynamic>{};
      return PrivateAiAnswer.fromJson(data);
    } on DioException catch (e) {
      final int? status = e.response?.statusCode;
      if (status == 404) {
        throw const AppException(
          'Private AI answers are not available yet.',
          code: 'ask_ai_unavailable',
        );
      }
      final Object? raw = e.response?.data;
      final String message = raw is Map<String, dynamic>
          ? (raw['message']?.toString() ?? 'Could not ask the AI.')
          : 'Could not ask the AI.';
      throw AppException(message);
    }
  }

  /// Sends a photo or video: uploads the file first (shared
  /// [MediaUploader], presign → PUT → complete, with [onProgress] for
  /// the composer's progress bar), then sends the message with the
  /// ready asset's id and the optional [caption] as content. The
  /// optimistic bubble shows the LOCAL file immediately (status
  /// sending) so the sender sees their photo while it uploads; on
  /// server confirm the local path is kept (instant rendering on this
  /// device) while the server's media id is recorded for forwarding.
  /// An upload failure marks the bubble failed and rethrows — the UI
  /// reports it honestly instead of showing a sent photo that never
  /// left the device.
  ///
  /// [compressImage] (default true) applies to photos only: false
  /// ("Original quality") skips the client-side compression entirely
  /// and uploads the original bytes. Video is never compressed either
  /// way. A retry of a failed media send re-reads the persisted
  /// default ([loadDefaultImageQuality]) — the failed message does not
  /// carry the per-send choice.
  Future<void> sendMedia({
    required File file,
    required MessageType type,
    String? caption,
    String? senderId,
    String? replyToId,
    bool compressImage = true,
    void Function(int sent, int total)? onProgress,
  }) async {
    assert(type == MessageType.image || type == MessageType.video);
    final String localId = 'local-${DateTime.now().microsecondsSinceEpoch}';
    final Message optimistic = Message(
      id: localId,
      conversationId: _conversationId,
      senderId: senderId ?? '',
      type: type,
      text: caption,
      mediaUrl: file.path,
      createdAt: DateTime.now(),
      status: MessageStatus.sending,
      replyToId: replyToId,
    );
    final List<Message> current = state.valueOrNull ?? <Message>[];
    state = AsyncValue.data(<Message>[...current, optimistic]);
    // Send swoosh on TAP (fix round): fires with the optimistic bubble,
    // before the upload + server await — see sendText.
    unawaited(ref.read(soundServiceProvider).playSend());
    try {
      final MediaUploadResult uploaded =
          await ref.read(mediaUploaderProvider).uploadFile(
                file,
                compressImage: compressImage,
                onProgress: onProgress,
              );
      final Message sent =
          await ref.read(chatRepositoryProvider).sendMessage(
                conversationId: _conversationId,
                type: type,
                text: caption,
                mediaId: uploaded.mediaId,
                replyToId: replyToId,
              );
      final List<Message> updated = (state.valueOrNull ?? <Message>[])
          .map(
            (Message m) => m.id == localId
                ? sent.copyWith(mediaUrl: file.path)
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
            (Message m) =>
                m.id == localId ? m.copyWith(status: MessageStatus.failed) : m,
          )
          .toList();
      state = AsyncValue.data(updated);
      rethrow;
    }
  }

  /// Sends a voice note recorded on this device (Council proposal 3).
  ///
  /// Batch B: the audio is now UPLOADED via the shared uploader
  /// before sending (type `voice` + the ready asset's id), so the note
  /// plays on the other device from its `mediaUrl` — not just on the
  /// recorder's phone. The optimistic bubble keeps the local path (and
  /// duration) even after the server confirms, because the server
  /// round-trip does not return them. An upload failure marks the
  /// bubble failed and rethrows for the UI to report.
  Future<void> sendVoice({
    required String filePath,
    required int durationSeconds,
    String senderId = '',
    bool forwarded = false,
  }) async {
    if (durationSeconds < 1) return;
    final ChatRepository repository = ref.read(chatRepositoryProvider);
    final String localId = 'local-${DateTime.now().microsecondsSinceEpoch}';
    final Message optimistic = Message(
      id: localId,
      conversationId: _conversationId,
      senderId: senderId,
      type: MessageType.voice,
      mediaUrl: filePath,
      durationSeconds: durationSeconds,
      createdAt: DateTime.now(),
      status: MessageStatus.sending,
      forwarded: forwarded,
    );
    final List<Message> current = state.valueOrNull ?? <Message>[];
    state = AsyncValue.data(<Message>[...current, optimistic]);
    // Send swoosh on TAP (fix round): fires with the optimistic bubble,
    // before the upload + server await — see sendText.
    unawaited(ref.read(soundServiceProvider).playSend());
    try {
      // The recorder writes AAC-LC in a .m4a container; the backend's
      // allow-list has no audio/mp4, so the uploader sends it as
      // application/octet-stream (see contentTypeForFile) rather than
      // a mislabelled audio/mpeg.
      final MediaUploadResult uploaded =
          await ref.read(mediaUploaderProvider).uploadFile(
                File(filePath),
                compressImage: false,
              );
      final Message sent = await repository.sendMessage(
        conversationId: _conversationId,
        type: MessageType.voice,
        mediaId: uploaded.mediaId,
      );
      final List<Message> updated = (state.valueOrNull ?? <Message>[])
          .map(
            (Message m) => m.id == localId
                ? sent.copyWith(
                    mediaUrl: filePath,
                    durationSeconds: durationSeconds,
                    forwarded: forwarded ? true : null,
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
            (Message m) =>
                m.id == localId ? m.copyWith(status: MessageStatus.failed) : m,
          )
          .toList();
      state = AsyncValue.data(updated);
      rethrow;
    }
  }

  /// Sends the signature dolphin quick-reaction (item 42): a real
  /// message of type `dolphin` with empty content and no mediaId
  /// (backend `MessageType.DOLPHIN`, 2026-12-03). Same optimistic
  /// pattern as [sendText]: it appears immediately, flips to the
  /// server-confirmed message on success, and goes [MessageStatus.failed]
  /// with a Retry affordance on error. Rendered client-side from the
  /// bundled logo on every device, so it works in groups too.
  Future<void> sendDolphin(
      {String senderId = '', bool forwarded = false}) async {
    final ChatRepository repository = ref.read(chatRepositoryProvider);
    final String localId = 'local-${DateTime.now().microsecondsSinceEpoch}';
    final Message optimistic = Message(
      id: localId,
      conversationId: _conversationId,
      senderId: senderId,
      type: MessageType.dolphin,
      createdAt: DateTime.now(),
      status: MessageStatus.sending,
      forwarded: forwarded,
    );
    final List<Message> current = state.valueOrNull ?? <Message>[];
    state = AsyncValue.data(<Message>[...current, optimistic]);
    try {
      final Message sent = await repository.sendMessage(
        conversationId: _conversationId,
        type: MessageType.dolphin,
      );
      final List<Message> updated = (state.valueOrNull ?? <Message>[])
          .map(
            (Message m) => m.id == localId
                // The server echoes no forwarded flag: keep the
                // optimistic one on the confirmed message.
                ? sent.copyWith(forwarded: forwarded ? true : null)
                : m,
          )
          .toList();
      state = AsyncValue.data(updated);
      ref
          .read(conversationsProvider.notifier)
          .updateLastMessage(_conversationId, sent);
      // Dolphin whoosh (polish round, item 54): plays from this send
      // path. The swim overlay was removed in the fix round
      // (2026-12-09); the whoosh remains for old dolphin messages.
      unawaited(ref.read(soundServiceProvider).playDolphin());
    } on AppException {
      final List<Message> updated = (state.valueOrNull ?? <Message>[])
          .map(
            (Message m) =>
                m.id == localId ? m.copyWith(status: MessageStatus.failed) : m,
          )
          .toList();
      state = AsyncValue.data(updated);
      rethrow;
    }
  }

  /// Forwards [message] into this conversation (item 58): a normal
  /// send carrying the original content — text as text, a dolphin as
  /// a dolphin, an image / video / voice note by its media id when the
  /// server knows it (batch B: the asset already lives in storage, so
  /// forwarding reuses it instead of re-uploading). A voice note whose
  /// file is still on this device but has no media id yet falls back
  /// to re-uploading the local file. Returns false when there is
  /// nothing honest to forward (an image / video / file without a
  /// media id or a local file, or a voice note whose file is gone) —
  /// the caller reports that instead of sending a fake placeholder.
  /// No backend work: forwarding is a normal send.
  Future<bool> forwardMessage(
    Message message, {
    String senderId = '',
  }) async {
    if (message.type == MessageType.dolphin) {
      await sendDolphin(senderId: senderId, forwarded: true);
      return true;
    }
    if (message.type == MessageType.image ||
        message.type == MessageType.video ||
        message.type == MessageType.file) {
      final String? mediaId = message.mediaId;
      if (mediaId != null && mediaId.isNotEmpty) {
        await _forwardByMediaId(message, mediaId, senderId: senderId);
        return true;
      }
      return false;
    }
    if (message.type == MessageType.voice) {
      final String? mediaId = message.mediaId;
      if (mediaId != null && mediaId.isNotEmpty) {
        await _forwardByMediaId(message, mediaId, senderId: senderId);
        return true;
      }
      final String? path = message.mediaUrl;
      final int duration = message.durationSeconds ?? 0;
      if (path != null &&
          path.isNotEmpty &&
          !path.startsWith('http') &&
          duration >= 1 &&
          File(path).existsSync()) {
        await sendVoice(
          filePath: path,
          durationSeconds: duration,
          senderId: senderId,
          forwarded: true,
        );
        return true;
      }
      return false;
    }
    final String text = (message.text ?? '').trim();
    if (text.isNotEmpty) {
      await sendText(text, senderId: senderId, forwarded: true);
      return true;
    }
    return false;
  }

  /// Forwards a media message by its existing asset id: an optimistic
  /// bubble with the original's (remote) URL, then the server send.
  /// The file is never re-uploaded.
  Future<void> _forwardByMediaId(
    Message message,
    String mediaId, {
    String senderId = '',
  }) async {
    final ChatRepository repository = ref.read(chatRepositoryProvider);
    final String localId = 'local-${DateTime.now().microsecondsSinceEpoch}';
    final Message optimistic = Message(
      id: localId,
      conversationId: _conversationId,
      senderId: senderId,
      type: message.type,
      text: message.text,
      mediaId: mediaId,
      mediaUrl: message.mediaUrl,
      durationSeconds: message.durationSeconds,
      createdAt: DateTime.now(),
      status: MessageStatus.sending,
      forwarded: true,
    );
    final List<Message> current = state.valueOrNull ?? <Message>[];
    state = AsyncValue.data(<Message>[...current, optimistic]);
    // Send swoosh on TAP (fix round): fires with the optimistic bubble,
    // before the server await — see sendText.
    unawaited(ref.read(soundServiceProvider).playSend());
    try {
      final Message sent = await repository.sendMessage(
        conversationId: _conversationId,
        type: message.type,
        text: message.text,
        mediaId: mediaId,
      );
      final List<Message> updated = (state.valueOrNull ?? <Message>[])
          .map(
            (Message m) => m.id == localId
                // The server returns a fresh mediaUrl for the forwarded
                // asset; a response without one keeps the original's
                // URL instead of a bare media id that cannot render.
                ? (sent.mediaUrl == null
                    ? sent.copyWith(mediaUrl: message.mediaUrl)
                    : sent)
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
            (Message m) =>
                m.id == localId ? m.copyWith(status: MessageStatus.failed) : m,
          )
          .toList();
      state = AsyncValue.data(updated);
      rethrow;
    }
  }

  /// Retries a failed optimistic message by re-sending it and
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
    if (failed.type == MessageType.dolphin) {
      await sendDolphin(senderId: failed.senderId);
      return;
    }
    // A failed media send retries from the LOCAL file it still holds
    // (the optimistic bubble keeps the path): a photo/video re-uploads,
    // a voice note re-uploads its audio. A failed forward whose asset
    // already has a media id retries by id instead.
    if (failed.type == MessageType.image ||
        failed.type == MessageType.video) {
      final String? mediaId = failed.mediaId;
      final String? path = failed.mediaUrl;
      if (mediaId != null && mediaId.isNotEmpty) {
        await _forwardByMediaId(failed, mediaId, senderId: failed.senderId);
        return;
      }
      if (path != null && path.isNotEmpty && File(path).existsSync()) {
        // Retries use the persisted default quality: the failed
        // message does not carry the per-send choice.
        final ImageQuality retryQuality = await loadDefaultImageQuality();
        await sendMedia(
          file: File(path),
          type: failed.type,
          caption: failed.text,
          senderId: failed.senderId,
          replyToId: failed.replyToId,
          compressImage: retryQuality == ImageQuality.compressed,
        );
        return;
      }
      return;
    }
    if (failed.type == MessageType.voice) {
      final String? mediaId = failed.mediaId;
      if (mediaId != null && mediaId.isNotEmpty) {
        await _forwardByMediaId(failed, mediaId, senderId: failed.senderId);
        return;
      }
      final String? path = failed.mediaUrl;
      if (path != null &&
          path.isNotEmpty &&
          File(path).existsSync() &&
          (failed.durationSeconds ?? 0) >= 1) {
        await sendVoice(
          filePath: path,
          durationSeconds: failed.durationSeconds ?? 0,
          senderId: failed.senderId,
        );
        return;
      }
      return;
    }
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

  // ---- Phase 1 batch A: reactions, edit, silent delete, realtime ----

  /// Toggles the star on a message (`POST
  /// /conversations/:cid/messages/:mid/star`). Applies the toggle
  /// optimistically (same pattern as [toggleReaction]), then replaces
  /// the flag with the server-confirmed value; on failure the
  /// optimistic change is reverted and the error rethrown for the UI
  /// to report.
  Future<bool> toggleStar(String messageId) async {
    final List<Message> current = state.valueOrNull ?? <Message>[];
    final Message? target =
        current.where((Message m) => m.id == messageId).firstOrNull;
    if (target == null) return false;
    final bool optimistic = !target.starredByMe;
    _replaceMessage(target.copyWith(starredByMe: optimistic));
    try {
      final bool confirmed = await ref.read(chatRepositoryProvider).toggleStar(
            conversationId: _conversationId,
            messageId: messageId,
          );
      _replaceMessage(target.copyWith(starredByMe: confirmed));
      _bumpStarredVersion();
      return confirmed;
    } on AppException {
      _replaceMessage(target);
      _bumpStarredVersion();
      rethrow;
    }
  }

  /// Tells the Starred hub a star changed (item 46): the hub keeps
  /// its own loaded list, so without this it would only refresh on a
  /// manual pull. The bump fires after the server confirms (or after
  /// a failed toggle reverts), so a hub reload always reads the true
  /// server state.
  void _bumpStarredVersion() {
    ref.read(starredVersionProvider.notifier).state++;
  }

  /// Toggles one emoji reaction on a message. Applies the toggle
  /// optimistically (see [toggleReactionInList]), then replaces the list
  /// with the server-confirmed reactions; on failure the optimistic
  /// change is reverted and the error rethrown for the UI to report.
  Future<void> toggleReaction({
    required String messageId,
    required String emoji,
    required String userId,
  }) async {
    final List<Message> current = state.valueOrNull ?? <Message>[];
    final Message? target =
        current.where((Message m) => m.id == messageId).firstOrNull;
    if (target == null) return;
    final List<MessageReaction> optimistic =
        toggleReactionInList(target.reactions, emoji, userId);
    _replaceMessage(target.copyWith(reactions: optimistic));
    try {
      final List<MessageReaction> confirmed =
          await ref.read(chatRepositoryProvider).toggleReaction(
                conversationId: _conversationId,
                messageId: messageId,
                emoji: emoji,
              );
      _replaceMessage(target.copyWith(reactions: confirmed));
    } on AppException {
      _replaceMessage(target);
      rethrow;
    }
  }

  /// Edits the text of your own message (`PATCH .../messages/:mid`) and
  /// replaces it in the list with the server-confirmed message (which
  /// carries `editedAt`, shown as a small "edited" label in the bubble).
  Future<void> editMessage({
    required String messageId,
    required String text,
  }) async {
    final String trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final Message updated = await ref.read(chatRepositoryProvider).editMessage(
          conversationId: _conversationId,
          messageId: messageId,
          text: trimmed,
        );
    _replaceMessage(updated);
  }

  /// Deletes your own message. SILENT: the message is removed from the
  /// list immediately (and the id is recorded so search results drop it
  /// too) — no placeholder is ever shown. On failure the list is
  /// refreshed from the server to restore it, and the error is rethrown.
  Future<void> deleteMessage(String messageId) async {
    final List<Message> current = state.valueOrNull ?? <Message>[];
    state = AsyncValue.data(
      current.where((Message m) => m.id != messageId).toList(),
    );
    ref.read(deletedMessageIdsProvider.notifier).state = <String>{
      ...ref.read(deletedMessageIdsProvider),
      messageId,
    };
    try {
      await ref.read(chatRepositoryProvider).deleteMessage(
            conversationId: _conversationId,
            messageId: messageId,
          );
    } on AppException {
      await refresh();
      rethrow;
    }
  }

  /// Applies a realtime `message:new` event: inserts the message if it is
  /// not already in the list (e.g. the optimistic copy is replaced), and
  /// updates the conversation preview. A media id without a URL is
  /// resolved first (same as the page load) so the bubble renders.
  void applyRealtimeNew(Message message) {
    final List<Message> current = state.valueOrNull ?? <Message>[];
    if (current.any((Message m) => m.id == message.id)) {
      _replaceMessage(message);
      return;
    }
    state = AsyncValue.data(<Message>[...current, message]);
    ref
        .read(conversationsProvider.notifier)
        .updateLastMessage(_conversationId, message);
    unawaited(_resolveOne(message).then((Message resolved) {
      if (resolved.mediaUrl != message.mediaUrl) {
        _replaceMessage(resolved);
      }
    }));
  }

  /// Applies a realtime `message:edited` event.
  void applyRealtimeEdited(Message message) => _replaceMessage(message);

  /// Applies a realtime `message:deleted` event: silent removal, exactly
  /// like a local delete, and the id is recorded for search results.
  void applyRealtimeDeleted(String messageId) {
    final List<Message> current = state.valueOrNull ?? <Message>[];
    state = AsyncValue.data(
      current.where((Message m) => m.id != messageId).toList(),
    );
    ref.read(deletedMessageIdsProvider.notifier).state = <String>{
      ...ref.read(deletedMessageIdsProvider),
      messageId,
    };
  }

  /// Applies a realtime `message:reaction` event.
  void applyRealtimeReaction(
    String messageId,
    List<MessageReaction> reactions,
  ) {
    final List<Message> current = state.valueOrNull ?? <Message>[];
    final Message? target =
        current.where((Message m) => m.id == messageId).firstOrNull;
    if (target == null) return;
    _replaceMessage(target.copyWith(reactions: reactions));
  }

  void _replaceMessage(Message replacement) {
    final List<Message> current = state.valueOrNull ?? <Message>[];
    state = AsyncValue.data(
      current
          .map((Message m) => m.id == replacement.id ? replacement : m)
          .toList(),
    );
  }
}

/// The response of `POST /conversations/:id/ask-ai` (fix round,
/// item 17): the private answer plus the source messages it was drawn
/// from. Nothing here is persisted — the caller renders it locally only.
class PrivateAiAnswer {
  const PrivateAiAnswer({required this.reply, this.citations = const <MessageCitation>[]});

  /// Parses the `POST .../ask-ai` response: `{reply, citations?}`.
  /// A missing `reply` reads as an empty answer (the caller shows
  /// nothing rather than crashing); citations tolerate the memory-ask
  /// `snippet` shape too (see [parseCitations]).
  factory PrivateAiAnswer.fromJson(Map<String, dynamic> json) {
    return PrivateAiAnswer(
      reply: (json['reply'] as String?) ?? '',
      citations: parseCitations(json['citations']),
    );
  }

  final String reply;
  final List<MessageCitation> citations;
}

/// Bumped whenever a star changes anywhere (chat toggle, AI-chat
/// toggle, hub unstar), so the Starred hub — which keeps its own
/// loaded list — can reload live instead of waiting for a manual
/// refresh (item 46).
final starredVersionProvider = StateProvider<int>((ref) => 0);

/// Ids of messages known to be deleted (local delete or realtime
/// `message:deleted`). Search results are filtered against this set so a
/// deleted message never reappears from a cached search.
final deletedMessageIdsProvider =
    StateProvider<Set<String>>((ref) => <String>{});

/// Presence of one user, keyed by user id. Written by the realtime
/// service from `presence` socket events and from `GET /users/:id/presence`
/// when a DM opens. Null until the first fetch/event for that user.
final presenceProvider =
    StateProvider.family<UserPresence?, String>((ref, String userId) {
  return null;
});

/// Whether the realtime socket is currently connected. Presence is only
/// shown as certain while this is true — when the socket is down the chat
/// header shows no online / last-seen line at all.
final socketConnectedProvider = StateProvider<bool>((ref) => false);

/// User ids currently typing in a conversation, keyed by conversation id.
/// Wired to the realtime socket by [RealtimeChatService]: a `typing`
/// event adds the user, a `typing: false` event (or a few seconds without
/// a refresh) removes them. Never populated from fake data.
final typingUsersProvider =
    StateProvider.family<Set<String>, String>((ref, String conversationId) {
  return <String>{};
});

/// Display names of users typing in a conversation, for [TypingIndicator].
/// TODO: resolve user ids to display names via the users endpoint; this
/// provider currently mirrors [typingUsersProvider] ids as names. The chat
/// screen maps the DM partner's id to the conversation title before
/// rendering, so the common one-to-one case already shows a real name.
final typingNamesProvider =
    Provider.family<List<String>, String>((ref, String conversationId) {
  return ref.watch(typingUsersProvider(conversationId)).toList();
});
