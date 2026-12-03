import 'message.dart';

/// One starred message from `GET /starred`:
/// `{id, conversationId, conversationTitle?, senderId,
/// senderDisplayName?, type, content, createdAt, starredAt}`.
///
/// The list is newest first; `total` comes back alongside `items` so
/// the hub can page with `limit`/`offset`.
class StarredMessage {
  const StarredMessage({
    required this.id,
    required this.conversationId,
    this.conversationTitle,
    required this.senderId,
    this.senderDisplayName,
    required this.type,
    this.content,
    required this.createdAt,
    required this.starredAt,
  });

  factory StarredMessage.fromJson(Map<String, dynamic> json) {
    return StarredMessage(
      id: json['id'] as String,
      conversationId: (json['conversationId'] as String?) ?? '',
      conversationTitle: json['conversationTitle'] as String?,
      senderId: (json['senderId'] as String?) ?? '',
      senderDisplayName: json['senderDisplayName'] as String?,
      type: MessageTypeApi.fromApi(json['type'] as String?),
      content: (json['content'] as String?) ?? json['text'] as String?,
      createdAt: json['createdAt'] == null
          ? DateTime.now()
          : DateTime.parse(json['createdAt'] as String),
      starredAt: json['starredAt'] == null
          ? DateTime.now()
          : DateTime.parse(json['starredAt'] as String),
    );
  }

  final String id;
  final String conversationId;
  final String? conversationTitle;
  final String senderId;
  final String? senderDisplayName;
  final MessageType type;
  final String? content;
  final DateTime createdAt;
  final DateTime starredAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'conversationId': conversationId,
        if (conversationTitle != null) 'conversationTitle': conversationTitle,
        'senderId': senderId,
        if (senderDisplayName != null)
          'senderDisplayName': senderDisplayName,
        'type': type.apiValue,
        if (content != null) 'content': content,
        'createdAt': createdAt.toIso8601String(),
        'starredAt': starredAt.toIso8601String(),
      };
}

/// One page of `GET /starred`: the items plus the server-side total
/// so the hub knows whether another page exists.
class StarredPage {
  const StarredPage({required this.items, required this.total});

  factory StarredPage.fromJson(Map<String, dynamic> json) {
    final List<dynamic> raw =
        (json['items'] as List<dynamic>?) ?? const <dynamic>[];
    return StarredPage(
      items: raw
          .whereType<Map<String, dynamic>>()
          .map(StarredMessage.fromJson)
          .toList(),
      total: (json['total'] as num?)?.toInt() ?? raw.length,
    );
  }

  final List<StarredMessage> items;
  final int total;
}
