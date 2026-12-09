// BlablaX — AI models.
//
// No provider API keys live in this app. Credentials stay on the backend
// AI Gateway; the app only references model/agent ids returned by it.

/// An AI model available through the backend AI Gateway.
class AiModel {
  const AiModel({
    required this.id,
    required this.provider,
    required this.displayName,
    required this.description,
    required this.contextWindow,
    required this.supportsStreaming,
    required this.supportsVision,
    required this.isPremium,
    this.enabled = true,
  });

  factory AiModel.fromJson(Map<String, dynamic> json) => AiModel(
        id: json['id'] as String,
        provider: json['provider'] as String,
        displayName: json['displayName'] as String? ??
            json['display_name'] as String? ??
            '',
        description: json['description'] as String? ?? '',
        contextWindow: json['contextWindow'] as int? ??
            json['context_window'] as int? ??
            0,
        supportsStreaming: json['supportsStreaming'] as bool? ??
            json['supports_streaming'] as bool? ??
            false,
        supportsVision: json['supportsVision'] as bool? ??
            json['supports_vision'] as bool? ??
            false,
        isPremium: json['isPremium'] as bool? ??
            json['is_premium'] as bool? ??
            false,
        // Fix round 2, item 8b: the backend marks dead models
        // `enabled: false` (the two Gemini models) — a model the
        // backend lists without the flag is enabled (older payloads).
        enabled: json['enabled'] as bool? ??
            json['isEnabled'] as bool? ??
            json['is_enabled'] as bool? ??
            true,
      );

  final String id;
  final String provider;
  final String displayName;
  final String description;
  final int contextWindow;
  final bool supportsStreaming;
  final bool supportsVision;
  final bool isPremium;

  /// Whether the backend still serves this model. Disabled models are
  /// hidden from the model picker and never become the default — they
  /// stay listed by the backend so the app can tell the user why a
  /// previously picked model vanished, instead of crashing on an
  /// unknown id.
  final bool enabled;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'provider': provider,
        'displayName': displayName,
        'description': description,
        'contextWindow': contextWindow,
        'supportsStreaming': supportsStreaming,
        'supportsVision': supportsVision,
        'isPremium': isPremium,
        'enabled': enabled,
      };

  AiModel copyWith({
    String? id,
    String? provider,
    String? displayName,
    String? description,
    int? contextWindow,
    bool? supportsStreaming,
    bool? supportsVision,
    bool? isPremium,
    bool? enabled,
  }) =>
      AiModel(
        id: id ?? this.id,
        provider: provider ?? this.provider,
        displayName: displayName ?? this.displayName,
        description: description ?? this.description,
        contextWindow: contextWindow ?? this.contextWindow,
        supportsStreaming: supportsStreaming ?? this.supportsStreaming,
        supportsVision: supportsVision ?? this.supportsVision,
        isPremium: isPremium ?? this.isPremium,
        enabled: enabled ?? this.enabled,
      );
}

/// A configured AI agent (persona + instructions + model + tools).
class AiAgent {
  const AiAgent({
    required this.id,
    required this.name,
    required this.description,
    this.avatarUrl,
    required this.systemInstructions,
    required this.modelId,
    required this.toolPermissions,
    required this.isEnabled,
    required this.createdBy,
    required this.createdAt,
  });

  factory AiAgent.fromJson(Map<String, dynamic> json) => AiAgent(
        id: json['id'] as String,
        name: json['name'] as String,
        description: json['description'] as String? ?? '',
        avatarUrl: json['avatarUrl'] as String? ?? json['avatar_url'] as String?,
        systemInstructions: json['systemInstructions'] as String? ??
            json['system_instructions'] as String? ??
            '',
        modelId:
            json['modelId'] as String? ?? json['model_id'] as String? ?? '',
        toolPermissions: (json['toolPermissions'] as List<dynamic>? ??
                json['tool_permissions'] as List<dynamic>? ??
                const <dynamic>[])
            .map((e) => e.toString())
            .toList(),
        isEnabled: json['isEnabled'] as bool? ??
            json['is_enabled'] as bool? ??
            true,
        createdBy:
            json['createdBy'] as String? ?? json['created_by'] as String? ?? '',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );

  final String id;
  final String name;
  final String description;
  final String? avatarUrl;
  final String systemInstructions;
  final String modelId;
  final List<String> toolPermissions;
  final bool isEnabled;
  final String createdBy;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'description': description,
        'avatarUrl': avatarUrl,
        'systemInstructions': systemInstructions,
        'modelId': modelId,
        'toolPermissions': toolPermissions,
        'isEnabled': isEnabled,
        'createdBy': createdBy,
        'createdAt': createdAt.toIso8601String(),
      };

  AiAgent copyWith({
    String? id,
    String? name,
    String? description,
    String? avatarUrl,
    String? systemInstructions,
    String? modelId,
    List<String>? toolPermissions,
    bool? isEnabled,
    String? createdBy,
    DateTime? createdAt,
  }) =>
      AiAgent(
        id: id ?? this.id,
        name: name ?? this.name,
        description: description ?? this.description,
        avatarUrl: avatarUrl ?? this.avatarUrl,
        systemInstructions: systemInstructions ?? this.systemInstructions,
        modelId: modelId ?? this.modelId,
        toolPermissions: toolPermissions ?? this.toolPermissions,
        isEnabled: isEnabled ?? this.isEnabled,
        createdBy: createdBy ?? this.createdBy,
        createdAt: createdAt ?? this.createdAt,
      );
}

enum AiMessageRole { user, assistant, system }

/// One chunk of a streamed AI reply.
///
/// The stream used to yield bare strings, so the app could never learn
/// WHICH model actually answered — after a backend failover the reply
/// may come from a different model than the one requested (fix round 2,
/// item 8c: `gpt-oss-20b` silently answered via Qwen). The backend
/// reports the serving model id in a `model` field on its SSE frames;
/// the repository attaches it here, and the provider records it on the
/// assistant message so the screen can show "Answered by …" honestly.
/// [model] is null on frames that carry no serving-model info.
class AiChatChunk {
  const AiChatChunk({required this.text, this.model});

  final String text;

  /// The model id that served this reply, when the backend reported it.
  final String? model;
}

/// A single message in an AI chat conversation.
class AiChatMessage {
  const AiChatMessage({
    required this.id,
    required this.role,
    required this.content,
    this.modelId,
    this.servingModelId,
    this.tokenUsage,
    required this.createdAt,
    this.isStreaming = false,
    this.hasError = false,
    this.replyToId,
    this.replyToExcerpt,
  });

  factory AiChatMessage.fromJson(Map<String, dynamic> json) {
    final roleRaw = (json['role'] as String? ?? 'user').toLowerCase();
    final role = roleRaw == 'assistant'
        ? AiMessageRole.assistant
        : roleRaw == 'system'
            ? AiMessageRole.system
            : AiMessageRole.user;
    return AiChatMessage(
      id: json['id'] as String,
      role: role,
      content: json['content'] as String? ?? '',
      modelId: json['modelId'] as String? ?? json['model_id'] as String?,
      servingModelId: json['servingModelId'] as String? ??
          json['serving_model_id'] as String?,
      tokenUsage: json['tokenUsage'] as int? ?? json['token_usage'] as int?,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      isStreaming: json['isStreaming'] as bool? ?? false,
      // Reply quote (round 4, item 38): tolerant of older saves that
      // have neither field — a missing quote is just "no quote".
      replyToId: json['replyToId'] as String? ?? json['reply_to_id'] as String?,
      replyToExcerpt:
          json['replyToExcerpt'] as String? ?? json['reply_to_excerpt'] as String?,
    );
  }

  final String id;
  final AiMessageRole role;
  final String content;
  final String? modelId;

  /// The model that ACTUALLY served this reply, as reported by the
  /// backend (fix round 2, item 8c). Null when the backend never said
  /// — the screen then shows no "answered by" label rather than
  /// guessing from the requested model, which may have failed over.
  /// Persisted with the message, so the label survives a restart.
  final String? servingModelId;

  final int? tokenUsage;
  final DateTime createdAt;
  final bool isStreaming;
  final bool hasError;

  /// The message this one replies to (round 4, item 38 — Reply quotes
  /// the message in the follow-up). Only the id and a short excerpt
  /// are kept, so the quote still renders if the original is later
  /// deleted. Null for a message that is not a reply.
  final String? replyToId;
  final String? replyToExcerpt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'role': role.name,
        'content': content,
        'modelId': modelId,
        'servingModelId': servingModelId,
        'tokenUsage': tokenUsage,
        'createdAt': createdAt.toIso8601String(),
        'isStreaming': isStreaming,
        'replyToId': replyToId,
        'replyToExcerpt': replyToExcerpt,
      };

  AiChatMessage copyWith({
    String? id,
    AiMessageRole? role,
    String? content,
    String? modelId,
    String? servingModelId,
    int? tokenUsage,
    DateTime? createdAt,
    bool? isStreaming,
    bool? hasError,
    String? replyToId,
    String? replyToExcerpt,
  }) =>
      AiChatMessage(
        id: id ?? this.id,
        role: role ?? this.role,
        content: content ?? this.content,
        modelId: modelId ?? this.modelId,
        servingModelId: servingModelId ?? this.servingModelId,
        tokenUsage: tokenUsage ?? this.tokenUsage,
        createdAt: createdAt ?? this.createdAt,
        isStreaming: isStreaming ?? this.isStreaming,
        hasError: hasError ?? this.hasError,
        replyToId: replyToId ?? this.replyToId,
        replyToExcerpt: replyToExcerpt ?? this.replyToExcerpt,
      );
}

/// The history that may be sent to the backend for a chat turn: only
/// sound, complete turns — the last user message and the successful
/// turns before it.
///
/// A failed turn must never ride along into the next request. Every
/// failed turn leaves an assistant placeholder behind in the
/// conversation — empty content, or the partial text accumulated
/// before a stream died mid-reply, marked [AiChatMessage.hasError] —
/// and the next send used to re-send it verbatim as
/// `{"role": "assistant", "content": ""}` (live report 2026-12-09:
/// four failures in a row in one chat, fixed only by starting a new
/// chat, which has no such turn). The same holds for a turn with no
/// text at all (empty or whitespace-only — including a failed turn
/// reloaded from disk, where `hasError` was never persisted) and for
/// a still-streaming placeholder, which is by definition not a
/// complete reply.
///
/// One central definition, applied at both gates: the provider builds
/// its request history through it (so normal sends and
/// `editAndResend` retries are covered together) and the repository
/// applies it again before mapping to the wire (so no future caller
/// can send a poisoned history). The on-screen conversation is
/// untouched — failed bubbles stay visible with their retry button.
/// A clean history passes through unchanged.
List<AiChatMessage> sanitizeAiChatHistory(List<AiChatMessage> history) {
  return history
      .where((AiChatMessage m) =>
          !m.hasError && !m.isStreaming && m.content.trim().isNotEmpty)
      .toList();
}

/// Token/quota usage for the current user/period.
class AiUsage {
  const AiUsage({
    required this.tokensUsed,
    required this.quota,
    required this.costEstimate,
  });

  factory AiUsage.fromJson(Map<String, dynamic> json) => AiUsage(
        // The backend's usage endpoint returns `totalTokens` /
        // `estimatedCostUsd`; accept those as well as the older
        // `tokensUsed` / `costEstimate` names. Without this fallback
        // the counter parsed as 0 and always showed "0 / 0 tokens".
        tokensUsed: json['tokensUsed'] as int? ??
            json['tokens_used'] as int? ??
            json['totalTokens'] as int? ??
            json['total_tokens'] as int? ??
            0,
        quota: json['quota'] as int? ?? 0,
        costEstimate: (json['costEstimate'] as num? ??
                json['cost_estimate'] as num? ??
                json['estimatedCostUsd'] as num? ??
                json['estimated_cost_usd'] as num? ??
                0)
            .toDouble(),
      );

  final int tokensUsed;
  final int quota;
  final double costEstimate;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'tokensUsed': tokensUsed,
        'quota': quota,
        'costEstimate': costEstimate,
      };

  AiUsage copyWith({
    int? tokensUsed,
    int? quota,
    double? costEstimate,
  }) =>
      AiUsage(
        tokensUsed: tokensUsed ?? this.tokensUsed,
        quota: quota ?? this.quota,
        costEstimate: costEstimate ?? this.costEstimate,
      );
}

/// Size of a generated image (`POST /ai/image/generate` `size` field).
enum AiImageSize {
  square('1024x1024', 1024, 1024),
  portrait('768x1152', 768, 1152),
  landscape('1152x768', 1152, 768);

  const AiImageSize(this.apiValue, this.width, this.height);

  /// Value sent to the backend (`size` field).
  final String apiValue;
  final int width;
  final int height;
}

/// A generated image (Round 1, item 15): the B2 media asset behind it
/// plus the short-lived presigned preview URL. `mediaId` is the
/// permanent reference — the app sends it into a chat as a normal
/// image message; `mediaUrl` is preview-only (15-minute TTL) and is
/// never stored as the reference.
class GeneratedImage {
  const GeneratedImage({
    required this.mediaId,
    required this.mediaUrl,
    required this.prompt,
  });

  factory GeneratedImage.fromJson(Map<String, dynamic> json) =>
      GeneratedImage(
        mediaId: json['mediaId'] as String? ?? json['media_id'] as String? ?? '',
        mediaUrl: json['mediaUrl'] as String? ?? json['media_url'] as String? ?? '',
        prompt: json['prompt'] as String? ?? '',
      );

  final String mediaId;
  final String mediaUrl;
  final String prompt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'mediaId': mediaId,
        'mediaUrl': mediaUrl,
        'prompt': prompt,
      };

  GeneratedImage copyWith({String? mediaId, String? mediaUrl, String? prompt}) =>
      GeneratedImage(
        mediaId: mediaId ?? this.mediaId,
        mediaUrl: mediaUrl ?? this.mediaUrl,
        prompt: prompt ?? this.prompt,
      );

  /// The server does not echo the prompt back; the repository attaches
  /// it so the screen can show (and send) the image with its prompt.
  GeneratedImage copyWithPrompt(String prompt) => copyWith(prompt: prompt);
}
