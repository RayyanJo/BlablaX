// BlablaX — Conversation Memory models (round: @AI + conversation memory).
//
// Wire shapes are the memory API contract, verbatim:
// - POST /memory/imports -> {importId, messageCount, participants: [names]}
// - GET  /memory/imports -> [{id, title, messageCount, createdAt}]
// - POST /memory/ask    -> {answer, citations: [{messageId, snippet,
//   senderName, createdAt}]}
// - GET  /conversations/:id/decisions -> [{id, text,
//   kind: 'decision'|'appointment', dueAt?, messageId?, createdBy, createdAt}]
// - POST /conversations/:id/guest-link -> {token, url}

/// One imported WhatsApp export, as listed by `GET /memory/imports`.
class MemoryImport {
  const MemoryImport({
    required this.id,
    required this.title,
    required this.messageCount,
    this.createdAt,
  });

  factory MemoryImport.fromJson(Map<String, dynamic> json) {
    return MemoryImport(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      messageCount: (json['messageCount'] as num?)?.toInt() ?? 0,
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.tryParse(json['createdAt'] as String),
    );
  }

  final String id;
  final String title;
  final int messageCount;
  final DateTime? createdAt;
}

/// Result of `POST /memory/imports` (multipart `file` + confirmRights=true).
class MemoryImportResult {
  const MemoryImportResult({
    required this.importId,
    required this.messageCount,
    required this.participants,
  });

  factory MemoryImportResult.fromJson(Map<String, dynamic> json) {
    final List<dynamic> raw =
        (json['participants'] as List<dynamic>?) ?? const <dynamic>[];
    return MemoryImportResult(
      importId: json['importId'] as String? ?? '',
      messageCount: (json['messageCount'] as num?)?.toInt() ?? 0,
      participants: raw.map((e) => e.toString()).toList(),
    );
  }

  final String importId;
  final int messageCount;
  final List<String> participants;
}

/// One citation backing an answer from `POST /memory/ask`.
class MemoryCitation {
  const MemoryCitation({
    required this.messageId,
    required this.snippet,
    this.senderName,
    this.createdAt,
  });

  factory MemoryCitation.fromJson(Map<String, dynamic> json) {
    return MemoryCitation(
      messageId: json['messageId'] as String? ?? '',
      snippet: json['snippet'] as String? ?? '',
      senderName: json['senderName'] as String?,
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.tryParse(json['createdAt'] as String),
    );
  }

  final String messageId;
  final String snippet;
  final String? senderName;
  final DateTime? createdAt;
}

/// Answer of `POST /memory/ask`.
class MemoryAskAnswer {
  const MemoryAskAnswer({required this.answer, required this.citations});

  factory MemoryAskAnswer.fromJson(Map<String, dynamic> json) {
    final List<dynamic> raw =
        (json['citations'] as List<dynamic>?) ?? const <dynamic>[];
    return MemoryAskAnswer(
      answer: json['answer'] as String? ?? '',
      citations: raw
          .whereType<Map<String, dynamic>>()
          .map(MemoryCitation.fromJson)
          .toList(),
    );
  }

  final String answer;
  final List<MemoryCitation> citations;
}

/// A decision or appointment on a conversation's board.
class MemoryDecision {
  const MemoryDecision({
    required this.id,
    required this.text,
    required this.kind,
    this.dueAt,
    this.messageId,
    this.createdBy,
    this.createdAt,
  });

  factory MemoryDecision.fromJson(Map<String, dynamic> json) {
    return MemoryDecision(
      id: json['id'] as String? ?? '',
      text: json['text'] as String? ?? '',
      kind: json['kind'] as String? ?? 'decision',
      dueAt: json['dueAt'] == null
          ? null
          : DateTime.tryParse(json['dueAt'] as String),
      messageId: json['messageId'] as String?,
      createdBy: json['createdBy'] as String?,
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.tryParse(json['createdAt'] as String),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'text': text,
        'kind': kind,
        if (dueAt != null) 'dueAt': dueAt!.toIso8601String(),
      };

  final String id;
  final String text;

  /// 'decision' | 'appointment'.
  final String kind;
  final DateTime? dueAt;
  final String? messageId;
  final String? createdBy;
  final DateTime? createdAt;

  bool get isAppointment => kind == 'appointment';
}

/// A read-only guest link for a conversation.
///
/// The `url` is used verbatim as returned by the server — the app
/// never rebuilds it. It carries the API prefix:
/// `https://blablax-we.onrender.com/api/v1/guest/<token>`.
class GuestLink {
  const GuestLink({required this.token, required this.url, this.id, this.expiresAt});

  factory GuestLink.fromJson(Map<String, dynamic> json) {
    return GuestLink(
      token: json['token'] as String? ?? '',
      url: json['url'] as String? ?? '',
      // POST /conversations/:id/guest-link returns id + expiresAt as
      // well as token + url; the id is what DELETE needs.
      id: json['id'] as String?,
      expiresAt: json['expiresAt'] == null
          ? null
          : DateTime.tryParse(json['expiresAt'] as String),
    );
  }

  final String token;
  final String url;

  /// Identifier used by `DELETE /memory/guest-links/:id` — the
  /// server-returned id; the token only if no id was returned.
  final String? id;
  final DateTime? expiresAt;

  String get revokeId => id ?? token;
}
