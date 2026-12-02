/// Chat data models for BlablaX.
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
enum MessageType { text, image, video, file, voice, system }

extension MessageTypeApi on MessageType {
  /// Backend wire value (`backend/src/messages/dto.ts`).
  /// Note: the backend enum has no `video` value — video messages are
  /// sent as `file` with a media id until the backend adds `video`.
  String get apiValue {
    switch (this) {
      case MessageType.video:
        return 'file';
      default:
        return name;
    }
  }

  static MessageType fromApi(String? value) {
    switch (value) {
      case 'image':
        return MessageType.image;
      case 'file':
        return MessageType.file;
      case 'voice':
        return MessageType.voice;
      case 'system':
        return MessageType.system;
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

class Message {
  const Message({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.type,
    this.text,
    this.mediaUrl,
    this.durationSeconds,
    required this.createdAt,
    this.status = MessageStatus.sent,
    this.replyToId,
  });

  factory Message.fromJson(Map<String, dynamic> json) {
    // The backend returns `content` and `mediaId`; accept the app-facing
    // `text` / `mediaUrl` keys too so cached or realtime payloads keep working.
    final String? mediaId = json['mediaId'] as String?;
    return Message(
      id: json['id'] as String,
      conversationId: json['conversationId'] as String,
      senderId: json['senderId'] as String,
      type: MessageTypeApi.fromApi(json['type'] as String?),
      text: (json['text'] as String?) ?? json['content'] as String?,
      // TODO: `mediaId` is an id, not a URL. Resolve it to a downloadable
      // URL via the media endpoint before rendering; until then the id is
      // kept here so nothing is silently dropped.
      mediaUrl: (json['mediaUrl'] as String?) ?? mediaId,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt(),
      createdAt: json['createdAt'] == null
          ? DateTime.now()
          : DateTime.parse(json['createdAt'] as String),
      // TODO: the backend has no per-message delivery status; it only
      // returns `readBy: string[]`. Status is `read` when the payload says
      // so, otherwise `sent` — do not present it as a confirmed delivery.
      status: MessageStatusApi.fromApi(json['status'] as String?),
      replyToId: json['replyToId'] as String?,
    );
  }

  final String id;
  final String conversationId;
  final String senderId;
  final MessageType type;
  final String? text;
  final String? mediaUrl;
  final int? durationSeconds;
  final DateTime createdAt;
  final MessageStatus status;
  final String? replyToId;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'conversationId': conversationId,
        'senderId': senderId,
        'type': type.apiValue,
        if (text != null) 'content': text,
        if (mediaUrl != null) 'mediaId': mediaUrl,
        if (durationSeconds != null) 'durationSeconds': durationSeconds,
        'createdAt': createdAt.toIso8601String(),
        'status': status.name,
        if (replyToId != null) 'replyToId': replyToId,
      };

  Message copyWith({
    String? id,
    String? conversationId,
    String? senderId,
    MessageType? type,
    String? text,
    String? mediaUrl,
    int? durationSeconds,
    DateTime? createdAt,
    MessageStatus? status,
    String? replyToId,
  }) {
    return Message(
      id: id ?? this.id,
      conversationId: conversationId ?? this.conversationId,
      senderId: senderId ?? this.senderId,
      type: type ?? this.type,
      text: text ?? this.text,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      createdAt: createdAt ?? this.createdAt,
      status: status ?? this.status,
      replyToId: replyToId ?? this.replyToId,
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
    this.isMuted = false,
  });

  factory Conversation.fromJson(Map<String, dynamic> json) {
    final String type = (json['type'] as String?) ?? 'dm';
    final List<dynamic> rawParticipants =
        (json['participants'] as List<dynamic>?) ??
            (json['participantIds'] as List<dynamic>?) ??
            const <dynamic>[];
    final List<String> participantIds = rawParticipants.map<String>((dynamic p) {
      if (p is String) return p;
      if (p is Map<String, dynamic>) return p['userId'] as String? ?? '';
      return '';
    }).where((String id) => id.isNotEmpty).toList();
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
      isMuted: json['isMuted'] as bool? ?? false,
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
  final bool isMuted;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'type': isGroup ? 'group' : 'dm',
        if (avatarUrl != null) 'avatarUrl': avatarUrl,
        if (lastMessage != null) 'lastMessage': lastMessage!.toJson(),
        'unreadCount': unreadCount,
        'updatedAt': updatedAt.toIso8601String(),
        'participantIds': participantIds,
        'isMuted': isMuted,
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
    bool? isMuted,
  }) {
    return Conversation(
      id: id ?? this.id,
      title: title ?? this.title,
      isGroup: isGroup ?? this.isGroup,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      lastMessage: lastMessage ?? this.lastMessage,
      unreadCount: unreadCount ?? this.unreadCount,
      updatedAt: updatedAt ?? this.updatedAt,
      participantIds: participantIds ?? this.participantIds,
      isMuted: isMuted ?? this.isMuted,
    );
  }
}
