import 'package:blablax/l10n/gen/app_localizations.dart';

/// Chat data models for BlablaX.
///
///
/// Backend field names (`backend/src/messages/`, `backend/src/conversations/`):
/// a message carries `content` (not `text`), `mediaId` (not `mediaUrl`),
/// `replyToId`, `readBy` and no delivery `status`; a conversation carries
/// `type` (`dm` | `group` | `channel`), `participants` as
/// `[{ userId, role, joinedAt }]`, `createdBy` and `createdAt`, and no
/// `lastMessage`, `unreadCount`, `updatedAt` or `isMuted`. The models below
/// keep the app-facing field names from the feature spec and map the backend
/// fields onto them, with TODOs where the backend does not (yet) provide a
/// value. Do not treat the mapped defaults (e.g. `status: sent`) as data the
/// server confirmed.
enum MessageType { text, image, video, file, voice, system, dolphin }

extension MessageTypeApi on MessageType {
  /// Backend wire value (`backend/src/messages/dto.ts`). Batch B: the
  /// backend now accepts `video` as its own type (it used to be sent
  /// as `file` — see the old note below; kept here so a server that
  /// has not shipped the new enum yet still gets a readable type).
  String get apiValue => name;

  static MessageType fromApi(String? value) {
    switch (value) {
      case 'image':
        return MessageType.image;
      case 'video':
        return MessageType.video;
      case 'file':
        return MessageType.file;
      case 'voice':
        return MessageType.voice;
      case 'system':
        return MessageType.system;
      case 'dolphin':
        return MessageType.dolphin;
      case 'text':
      default:
        return MessageType.text;
    }
  }
}

enum MessageStatus { sending, sent, delivered, read, failed }

extension MessageStatusApi on MessageStatus {
  static MessageStatus fromApi(String? value) {
    switch (value) {
      case 'sending':
        return MessageStatus.sending;
      case 'delivered':
        return MessageStatus.delivered;
      case 'read':
        return MessageStatus.read;
      case 'failed':
        return MessageStatus.failed;
      case 'sent':
      default:
        return MessageStatus.sent;
    }
  }
}

/// One emoji reaction summary on a message, as returned by the backend:
/// `{emoji, count, userIds, reactedByMe}`.
class MessageReaction {
  const MessageReaction({
    required this.emoji,
    required this.count,
    required this.userIds,
    required this.reactedByMe,
  });

  factory MessageReaction.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawUserIds =
        (json['userIds'] as List<dynamic>?) ?? const <dynamic>[];
    return MessageReaction(
      emoji: (json['emoji'] as String?) ?? '',
      count: (json['count'] as num?)?.toInt() ?? rawUserIds.length,
      userIds: rawUserIds.map((dynamic id) => id.toString()).toList(),
      reactedByMe: json['reactedByMe'] as bool? ?? false,
    );
  }

  final String emoji;
  final int count;
  final List<String> userIds;
  final bool reactedByMe;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'emoji': emoji,
        'count': count,
        'userIds': userIds,
        'reactedByMe': reactedByMe,
      };

  MessageReaction copyWith({
    String? emoji,
    int? count,
    List<String>? userIds,
    bool? reactedByMe,
  }) {
    return MessageReaction(
      emoji: emoji ?? this.emoji,
      count: count ?? this.count,
      userIds: userIds ?? this.userIds,
      reactedByMe: reactedByMe ?? this.reactedByMe,
    );
  }
}

/// Parses the backend `reactions` array; tolerates a missing/null value.
List<MessageReaction> parseReactions(dynamic raw) {
  final List<dynamic> list = (raw as List<dynamic>?) ?? const <dynamic>[];
  return list
      .whereType<Map<String, dynamic>>()
      .map(MessageReaction.fromJson)
      .toList();
}

/// Pure optimistic toggle used by [ChatNotifier.toggleReaction] before the
/// server confirms: adds the emoji for [userId] (or removes it when the
/// user already reacted with it) and drops entries whose count reaches 0.
/// `reactedByMe` is computed against [userId] — the caller passes the
/// signed-in user's id. The server response replaces this optimistic
/// list, so this is only the instant UI state.
List<MessageReaction> toggleReactionInList(
  List<MessageReaction> current,
  String emoji,
  String userId,
) {
  final List<MessageReaction> updated = <MessageReaction>[];
  bool found = false;
  for (final MessageReaction reaction in current) {
    if (reaction.emoji != emoji) {
      updated.add(reaction);
      continue;
    }
    found = true;
    final List<String> userIds = List<String>.of(reaction.userIds);
    if (userIds.contains(userId)) {
      userIds.remove(userId);
    } else {
      userIds.add(userId);
    }
    if (userIds.isNotEmpty) {
      updated.add(
        reaction.copyWith(
          count: userIds.length,
          userIds: userIds,
          reactedByMe: userIds.contains(userId),
        ),
      );
    }
  }
  if (!found) {
    updated.add(
      MessageReaction(
        emoji: emoji,
        count: 1,
        userIds: <String>[userId],
        reactedByMe: true,
      ),
    );
  }
  return updated;
}

/// The quoted original of a reply, as returned by the backend in
/// `message.replyTo`: `{id, senderId, content}`. It is `null` when the
/// original was deleted — callers must render no quote at all in that
/// case, never a "deleted message" placeholder.
class QuotedMessage {
  const QuotedMessage({
    required this.id,
    required this.senderId,
    this.content,
  });

  factory QuotedMessage.fromJson(Map<String, dynamic> json) {
    return QuotedMessage(
      id: json['id'] as String,
      senderId: (json['senderId'] as String?) ?? '',
      content: (json['content'] as String?) ?? json['text'] as String?,
    );
  }

  final String id;
  final String senderId;
  final String? content;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'senderId': senderId,
        if (content != null) 'content': content,
      };
}

/// Presence of one user, from `GET /users/:id/presence`:
/// `{userId, online, lastSeenAt}`.
class UserPresence {
  const UserPresence({
    required this.userId,
    required this.online,
    this.lastSeenAt,
  });

  factory UserPresence.fromJson(Map<String, dynamic> json) {
    return UserPresence(
      userId: (json['userId'] as String?) ?? '',
      online: json['online'] as bool? ?? false,
      lastSeenAt: json['lastSeenAt'] == null
          ? null
          : DateTime.parse(json['lastSeenAt'] as String),
    );
  }

  final String userId;
  final bool online;
  final DateTime? lastSeenAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'userId': userId,
        'online': online,
        if (lastSeenAt != null) 'lastSeenAt': lastSeenAt!.toIso8601String(),
      };

  UserPresence copyWith({
    String? userId,
    bool? online,
    DateTime? lastSeenAt,
  }) {
    return UserPresence(
      userId: userId ?? this.userId,
      online: online ?? this.online,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    );
  }
}

/// One citation attached to an AI reply (fix round, item 16): the
/// @AI mention path returns the source messages the answer was drawn
/// from, as `citations: [{messageId, content}]` on the reply message
/// (the memory-ask API uses `snippet` instead of `content` — both
/// are accepted). The bubble renders each one as a tappable "Source"
/// chip that scrolls to the original message. Absent on older
/// payloads = no citations, never a crash.
class MessageCitation {
  const MessageCitation({required this.messageId, this.content});

  factory MessageCitation.fromJson(Map<String, dynamic> json) {
    return MessageCitation(
      messageId: (json['messageId'] as String?) ?? '',
      content: (json['content'] as String?) ??
          json['snippet'] as String?,
    );
  }

  final String messageId;
  final String? content;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'messageId': messageId,
        if (content != null) 'content': content,
      };
}

/// Parses the backend `citations` array; tolerates a missing/null value
/// and entries without a usable message id (dropped, never rendered).
List<MessageCitation> parseCitations(dynamic raw) {
  final List<dynamic> list = (raw as List<dynamic>?) ?? const <dynamic>[];
  return list
      .whereType<Map<String, dynamic>>()
      .map(MessageCitation.fromJson)
      .where((MessageCitation c) => c.messageId.isNotEmpty)
      .toList();
}

class Message {
  const Message({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.type,
    this.text,
    this.mediaId,
    this.mediaUrl,
    this.durationSeconds,
    required this.createdAt,
    this.status = MessageStatus.sent,
    this.replyToId,
    this.reactions = const <MessageReaction>[],
    this.editedAt,
    this.replyTo,
    this.starredByMe = false,
    this.forwarded = false,
    this.isAiReply = false,
    this.citations = const <MessageCitation>[],
    this.localOnly = false,
  });

  factory Message.fromJson(Map<String, dynamic> json) {
    // The backend returns `content`, `mediaId` and (for media
    // messages) `mediaUrl` — a fresh presigned GET URL. `mediaId` and
    // `mediaUrl` are kept SEPARATE: the id is what forwarding and
    // re-sends need, the URL is what rendering needs. Older payloads
    // that carry only `mediaId` leave `mediaUrl` null and the caller
    // resolves it via `GET /media/:id/url` (see ChatNotifier).
    final String? mediaId = json['mediaId'] as String?;
    final Map<String, dynamic>? replyToJson =
        json['replyTo'] as Map<String, dynamic>?;
    return Message(
      id: json['id'] as String,
      conversationId: json['conversationId'] as String,
      senderId: json['senderId'] as String,
      type: MessageTypeApi.fromApi(json['type'] as String?),
      text: (json['text'] as String?) ?? json['content'] as String?,
      mediaId: mediaId,
      mediaUrl: json['mediaUrl'] as String?,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt(),
      createdAt: json['createdAt'] == null
          ? DateTime.now()
          : DateTime.parse(json['createdAt'] as String),
      // TODO: the backend has no per-message delivery status; it only
      // returns `readBy: string[]`. Status is `read` when the payload says
      // so, otherwise `sent` — do not present it as a confirmed delivery.
      status: MessageStatusApi.fromApi(json['status'] as String?),
      replyToId:
          (json['replyToId'] as String?) ?? replyToJson?['id'] as String?,
      reactions: parseReactions(json['reactions']),
      editedAt: json['editedAt'] == null
          ? null
          : DateTime.parse(json['editedAt'] as String),
      // Null when the quoted original was deleted: the UI renders no
      // quote at all for such a message.
      replyTo: replyToJson == null ? null : QuotedMessage.fromJson(replyToJson),
      // `starredByMe` arrives on list/search/send/edit/markRead
      // responses; absent on older payloads means "not starred".
      starredByMe: json['starredByMe'] as bool? ?? false,
      // The backend has no forwarded flag yet, so a forwarded message
      // reloaded from the server reads false — the app keeps forwarded
      // ids locally (ForwardedMessageStore) so the label survives a
      // reload on this device.
      forwarded: json['forwarded'] as bool? ?? false,
      // Set by the backend when the sender is the BlablaX AI
      // assistant (ai@blablax.local): MessageBubble shows the AI
      // badge on these messages. Absent on older payloads = false.
      isAiReply: json['isAiReply'] as bool? ?? false,
      // Citations the @AI mention reply was drawn from (fix round,
      // item 16): `[{messageId, content}]` on the reply message.
      // Absent on older payloads and on human messages = none.
      citations: parseCitations(json['citations']),
      // Never set from the server: a local-only message (private
      // group @AI Q&A, item 17) is created on this device only and
      // never posted, so no payload ever carries it.
      localOnly: false,
    );
  }

  final String id;
  final String conversationId;
  final String senderId;
  final MessageType type;
  final String? text;

  /// The media asset's id (what the server stores). Present on image /
  /// video / voice / file messages; null on text/dolphin/system.
  final String? mediaId;

  /// A downloadable URL for the media: a fresh presigned GET URL from
  /// the server, or a local file path for an optimistic / unsent
  /// message (a voice draft, or a photo being uploaded). Null when the
  /// server sent only `mediaId` — resolve it before rendering.
  final String? mediaUrl;
  final int? durationSeconds;
  final DateTime createdAt;
  final MessageStatus status;
  final String? replyToId;

  /// Emoji reactions on this message (`[{emoji, count, userIds,
  /// reactedByMe}]`); empty when none.
  final List<MessageReaction> reactions;

  /// Set when the message was edited; null when never edited. The UI
  /// shows a small "edited" label from this, never from anything else.
  final DateTime? editedAt;

  /// The quoted original for a reply; null for non-replies and when the
  /// original was deleted.
  final QuotedMessage? replyTo;

  /// Whether the signed-in user starred this message. Set from the
  /// backend `starredByMe` field; false when the field is absent.
  final bool starredByMe;

  /// True when this message arrived here by forwarding (item 58). Set
  /// by the forwarding notifier call and kept in the local forwarded
  /// store — the backend stores no forwarded flag.
  final bool forwarded;

  /// True when the sender is the BlablaX AI assistant (@AI reply).
  /// Set from the backend `isAiReply` field; the bubble shows a small
  /// "AI" badge so the reply is never mistaken for a human's words.
  final bool isAiReply;

  /// Source messages the @AI reply was drawn from (fix round,
  /// item 16). Rendered as tappable "Source" chips under an AI reply;
  /// empty (the common case) renders nothing.
  final List<MessageCitation> citations;

  /// True for a message that exists ONLY on this device: a private
  /// group @AI question + answer (fix round, item 17) is shown in the
  /// chat but never posted to the server, so nobody else ever sees
  /// it. The bubble marks it "Only you can see this". Never set from
  /// a server payload and never sent to the server.
  final bool localOnly;

  /// Text for the conversation-list preview. A dolphin message has no
  /// text content, so it shows the localised "🐬 Dolphin" label instead
  /// of a blank line (or the misleading "No messages yet"). Media
  /// messages without a caption show their type label instead of an
  /// empty preview.
  String previewText(AppLocalizations l10n) {
    if (type == MessageType.dolphin) return l10n.dolphinMessage;
    if (text != null && text!.isNotEmpty) return text!;
    switch (type) {
      case MessageType.image:
        return l10n.imageMessage;
      case MessageType.video:
        return l10n.videoMessage;
      case MessageType.voice:
        return l10n.voiceNote;
      case MessageType.file:
        return l10n.file;
      case MessageType.dolphin:
      case MessageType.text:
      case MessageType.system:
        return '';
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'conversationId': conversationId,
        'senderId': senderId,
        'type': type.apiValue,
        if (text != null) 'content': text,
        if (mediaId != null) 'mediaId': mediaId,
        if (mediaUrl != null) 'mediaUrl': mediaUrl,
        if (durationSeconds != null) 'durationSeconds': durationSeconds,
        'createdAt': createdAt.toIso8601String(),
        'status': status.name,
        if (replyToId != null) 'replyToId': replyToId,
        if (reactions.isNotEmpty)
          'reactions':
              reactions.map((MessageReaction r) => r.toJson()).toList(),
        if (editedAt != null) 'editedAt': editedAt!.toIso8601String(),
        if (replyTo != null) 'replyTo': replyTo!.toJson(),
        'starredByMe': starredByMe,
        if (forwarded) 'forwarded': true,
        if (isAiReply) 'isAiReply': true,
        if (citations.isNotEmpty)
          'citations':
              citations.map((MessageCitation c) => c.toJson()).toList(),
        // localOnly is deliberately NOT serialised: a local-only
        // message must never be sent to the server.
      };

  Message copyWith({
    String? id,
    String? conversationId,
    String? senderId,
    MessageType? type,
    String? text,
    String? mediaId,
    String? mediaUrl,
    int? durationSeconds,
    DateTime? createdAt,
    MessageStatus? status,
    String? replyToId,
    List<MessageReaction>? reactions,
    DateTime? editedAt,
    QuotedMessage? replyTo,
    bool? starredByMe,
    bool? forwarded,
    bool? isAiReply,
    List<MessageCitation>? citations,
    bool? localOnly,
  }) {
    // Note: `editedAt` and `replyTo` cannot be cleared back to null via
    // copyWith (a null argument keeps the current value). Nothing in the
    // app needs to clear them: edits only set `editedAt`, and a deleted
    // original removes the whole message instead of clearing its quote.
    return Message(
      id: id ?? this.id,
      conversationId: conversationId ?? this.conversationId,
      senderId: senderId ?? this.senderId,
      type: type ?? this.type,
      text: text ?? this.text,
      mediaId: mediaId ?? this.mediaId,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      createdAt: createdAt ?? this.createdAt,
      status: status ?? this.status,
      replyToId: replyToId ?? this.replyToId,
      reactions: reactions ?? this.reactions,
      editedAt: editedAt ?? this.editedAt,
      replyTo: replyTo ?? this.replyTo,
      starredByMe: starredByMe ?? this.starredByMe,
      forwarded: forwarded ?? this.forwarded,
      isAiReply: isAiReply ?? this.isAiReply,
      citations: citations ?? this.citations,
      localOnly: localOnly ?? this.localOnly,
    );
  }
}

class Conversation {
  const Conversation({
    required this.id,
    required this.title,
    required this.isGroup,
    this.avatarUrl,
    this.lastMessage,
    this.unreadCount = 0,
    required this.updatedAt,
    required this.participantIds,
    this.participantRoles = const <String, String>{},
    this.isMuted = false,
    this.disappearingSeconds,
    this.archived = false,
  });

  factory Conversation.fromJson(Map<String, dynamic> json) {
    final String type = (json['type'] as String?) ?? 'dm';
    final List<dynamic> rawParticipants =
        (json['participants'] as List<dynamic>?) ??
            (json['participantIds'] as List<dynamic>?) ??
            const <dynamic>[];
    final List<String> participantIds = rawParticipants
        .map<String>((dynamic p) {
          if (p is String) return p;
          if (p is Map<String, dynamic>) return p['userId'] as String? ?? '';
          return '';
        })
        .where((String id) => id.isNotEmpty)
        .toList();
    // Roles come from the backend participants objects
    // (`GET /conversations` returns `{userId, role, joinedAt, muted}` per
    // participant — see backend pg-repositories `listParticipants`).
    // Unknown/absent roles default to 'member'; the server is the
    // authority (remove = owner only, add = owner/admin, role = owner
    // only — ConversationsService), the UI only hides what the server
    // would reject with 403.
    final Map<String, String> participantRoles = <String, String>{};
    for (final dynamic p in rawParticipants) {
      if (p is Map<String, dynamic>) {
        final String userId = p['userId'] as String? ?? '';
        if (userId.isNotEmpty) {
          participantRoles[userId] =
              (p['role'] as String?) ?? 'member';
        }
      }
    }
    final Map<String, dynamic>? lastMessageJson =
        json['lastMessage'] as Map<String, dynamic>?;
    return Conversation(
      id: json['id'] as String,
      title: (json['title'] as String?) ?? '',
      isGroup: type == 'group' || type == 'channel',
      avatarUrl: json['avatarUrl'] as String?,
      // TODO: the backend list endpoint returns no `lastMessage` or
      // `unreadCount` — the list shows no preview/count until the backend
      // (or a local cache) provides them.
      lastMessage:
          lastMessageJson == null ? null : Message.fromJson(lastMessageJson),
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      updatedAt: json['updatedAt'] == null
          ? (json['createdAt'] == null
              ? DateTime.now()
              : DateTime.parse(json['createdAt'] as String))
          : DateTime.parse(json['updatedAt'] as String),
      participantIds: participantIds,
      participantRoles: participantRoles,
      // The backend calls this field `muted` (ConversationsService
      // attaches the caller's own membership flag as `muted`; the old
      // `isMuted` key never arrives, so mute state never restored).
      // `isMuted` is kept as a fallback for cached/local payloads.
      isMuted:
          json['muted'] as bool? ?? json['isMuted'] as bool? ?? false,
      disappearingSeconds: (json['disappearingSeconds'] as num?)?.toInt(),
      archived: json['archived'] as bool? ?? false,
    );
  }

  final String id;
  final String title;
  final bool isGroup;
  final String? avatarUrl;
  final Message? lastMessage;
  final int unreadCount;
  final DateTime updatedAt;
  final List<String> participantIds;

  /// Per-participant role from the server (`owner` | `admin` |
  /// `member`), keyed by user id. Empty when the payload carried only
  /// bare ids (old cache) — callers treat a missing role as 'member'.
  final Map<String, String> participantRoles;

  final bool isMuted;

  /// The caller's role in this conversation ('owner' | 'admin' |
  /// 'member'; 'member' when unknown). Drives which group-management
  /// buttons the UI shows; the server still enforces every rule.
  String roleOf(String userId) => participantRoles[userId] ?? 'member';

  /// Disappearing-messages timer for this conversation in seconds, or
  /// null when the timer is off.
  final int? disappearingSeconds;

  /// Whether the conversation is archived. The default list endpoint
  /// excludes archived conversations, so the main list never shows
  /// one — this flag is carried so an archived item can still render
  /// its state on the Archived screen.
  final bool archived;

  /// The other participant of a one-to-one DM (fix round, item 6):
  /// the id whose public profile resolves the list title when the
  /// backend sent no title. Null for groups, for a DM with no other
  /// participant, and when [selfId] is not a participant at all.
  String? otherParticipantId(String selfId) {
    if (isGroup) return null;
    final List<String> others =
        participantIds.where((String id) => id != selfId).toList();
    if (others.isEmpty) return null;
    return others.first;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'type': isGroup ? 'group' : 'dm',
        if (avatarUrl != null) 'avatarUrl': avatarUrl,
        if (lastMessage != null) 'lastMessage': lastMessage!.toJson(),
        'unreadCount': unreadCount,
        'updatedAt': updatedAt.toIso8601String(),
        'participantIds': participantIds,
        'participants': participantIds
            .map((String userId) => <String, dynamic>{
                  'userId': userId,
                  'role': roleOf(userId),
                })
            .toList(),
        'muted': isMuted,
        'isMuted': isMuted,
        if (disappearingSeconds != null)
          'disappearingSeconds': disappearingSeconds,
        'archived': archived,
      };

  Conversation copyWith({
    String? id,
    String? title,
    bool? isGroup,
    String? avatarUrl,
    Message? lastMessage,
    int? unreadCount,
    DateTime? updatedAt,
    List<String>? participantIds,
    Map<String, String>? participantRoles,
    bool? isMuted,
    int? disappearingSeconds,
    bool? archived,
  }) {
    // `disappearingSeconds` cannot be cleared to null via copyWith (a
    // null argument keeps the current value). Use
    // [copyWithDisappearing] to turn the timer off.
    return Conversation(
      id: id ?? this.id,
      title: title ?? this.title,
      isGroup: isGroup ?? this.isGroup,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      lastMessage: lastMessage ?? this.lastMessage,
      unreadCount: unreadCount ?? this.unreadCount,
      updatedAt: updatedAt ?? this.updatedAt,
      participantIds: participantIds ?? this.participantIds,
      participantRoles: participantRoles ?? this.participantRoles,
      isMuted: isMuted ?? this.isMuted,
      disappearingSeconds: disappearingSeconds ?? this.disappearingSeconds,
      archived: archived ?? this.archived,
    );
  }

  /// Like [copyWith] but can set [disappearingSeconds] to null (timer off).
  Conversation copyWithDisappearing(int? disappearingSeconds) {
    return Conversation(
      id: id,
      title: title,
      isGroup: isGroup,
      avatarUrl: avatarUrl,
      lastMessage: lastMessage,
      unreadCount: unreadCount,
      updatedAt: updatedAt,
      participantIds: participantIds,
      participantRoles: participantRoles,
      isMuted: isMuted,
      disappearingSeconds: disappearingSeconds,
      archived: archived,
    );
  }
}
