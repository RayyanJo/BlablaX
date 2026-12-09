import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/features/ai/data/models/ai_models.dart';
import 'package:blablax/features/ai/data/repositories/ai_repository.dart';
import 'package:blablax/features/ai/presentation/providers/ai_provider.dart';

/// AI chat history sanitization (live report 2026-12-09 09:36–10:57).
///
/// Ibrahim's AI chat failed 4 times in a row; a NEW chat fixed it.
/// The old chat's history was the poison: every failed turn leaves an
/// assistant placeholder behind in the in-memory conversation — empty
/// content (or partial content when the stream died mid-reply) with
/// `hasError: true` — and the next send re-sent it verbatim as
/// `{"role": "assistant", "content": ""}`. A fresh chat has no such
/// turn, which is why it worked.
///
/// The sent history must therefore exclude (a) failed assistant
/// bubbles and (b) empty / whitespace-only turns, on every send —
/// normal send and retry alike — leaving only the last sound user
/// message and the successful turns before it. A clean history must
/// pass through unchanged.
///
/// These tests are written fail-first: they fail on the unsanitized
/// code (the request carries the poisoned turn) and pass once the
/// provider + repository sanitize the history before sending it.

// ------------------------------------------------------------------
// Repository level: the real AiRepositoryImpl + an adapter that
// captures the POST body actually put on the wire.
// ------------------------------------------------------------------

class _CapturingSseAdapter implements HttpClientAdapter {
  static const String _okSseBody =
      'data: {"delta": "أهلاً", "done": false}\n\ndata: [DONE]\n\n';

  /// The `data:` map of every POST the repository made, in order.
  final List<Map<String, dynamic>> capturedBodies =
      <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final Object? data = options.data;
    if (data is Map<String, dynamic>) capturedBodies.add(data);
    return ResponseBody.fromString(
      _okSseBody,
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>['text/event-stream'],
      },
    );
  }

  @override
  void close({bool force = false}) {}

  /// The `messages` list of the last captured POST, as role/content
  /// pairs — i.e. exactly what the server received.
  List<String> get lastSentMessages {
    final Map<String, dynamic> body = capturedBodies.last;
    final List<dynamic> messages = body['messages'] as List<dynamic>;
    return messages
        .map((Object? m) =>
            '${(m as Map<String, dynamic>)['role']}:${m['content']}')
        .toList();
  }
}

AiRepository _repository(_CapturingSseAdapter adapter) {
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'));
  dio.httpClientAdapter = adapter;
  return AiRepositoryImpl(dio);
}

AiChatMessage _msg(
  String id,
  AiMessageRole role,
  String content, {
  bool hasError = false,
  bool isStreaming = false,
}) =>
    AiChatMessage(
      id: id,
      role: role,
      content: content,
      createdAt: DateTime(2026, 12, 3),
      hasError: hasError,
      isStreaming: isStreaming,
    );

// ------------------------------------------------------------------
// Provider level: AiChatNotifier + a fake repository that records the
// full history it was handed on every send.
// ------------------------------------------------------------------

class _RecordingFakeAiRepository implements AiRepository {
  /// Error thrown by the NEXT sendChatMessage call (null = success).
  AppException? nextError;

  /// Reply streamed on success.
  String nextReply = 'أهلاً';

  /// The full history handed to sendChatMessage, per call, in order.
  final List<List<AiChatMessage>> sentHistories = <List<AiChatMessage>>[];

  @override
  Future<List<AiModel>> listModels() async => const <AiModel>[];

  @override
  Future<List<AiAgent>> listAgents() async => const <AiAgent>[];

  @override
  Future<AiAgent> getAgent(String agentId) => throw UnimplementedError();

  @override
  Future<AiAgent> createAgent(AiAgent agent) => throw UnimplementedError();

  @override
  Future<AiAgent> updateAgent(AiAgent agent) => throw UnimplementedError();

  @override
  Future<void> deleteAgent(String agentId) => throw UnimplementedError();

  @override
  Stream<AiChatChunk> sendChatMessage({
    required String modelId,
    required List<AiChatMessage> history,
    String? agentId,
  }) async* {
    sentHistories.add(List<AiChatMessage>.of(history));
    final AppException? error = nextError;
    nextError = null;
    if (error != null) throw error;
    yield AiChatChunk(text: nextReply);
  }

  @override
  Future<AiUsage> getUsage() => throw UnimplementedError();

  @override
  Future<GeneratedImage> generateImage({
    required String prompt,
    required AiImageSize size,
  }) =>
      throw UnimplementedError();
}

/// Role/content pairs of a history, for exact assertions on what was
/// actually sent.
List<String> _pairs(List<AiChatMessage> history) => history
    .map((AiChatMessage m) => '${m.role.name}:${m.content}')
    .toList();

const AppException _providerDown = AppException(
  'All free-tier AI providers failed, so no reply was generated.',
  code: 'ai_provider_down',
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('repository: the POST body never carries a failed or empty turn',
      () {
    test('a failed empty assistant turn is not sent', () async {
      final _CapturingSseAdapter adapter = _CapturingSseAdapter();
      final AiRepository repository = _repository(adapter);
      await repository
          .sendChatMessage(
            modelId: 'm1',
            history: <AiChatMessage>[
              _msg('u1', AiMessageRole.user, 'مرحبا'),
              // The failed turn: empty content, marked failed.
              _msg('a1', AiMessageRole.assistant, '', hasError: true),
              _msg('u2', AiMessageRole.user, 'سؤال ثاني'),
            ],
          )
          .toList();
      expect(
        adapter.lastSentMessages,
        <String>['user:مرحبا', 'user:سؤال ثاني'],
      );
    });

    test('a whitespace-only assistant turn is not sent', () async {
      final _CapturingSseAdapter adapter = _CapturingSseAdapter();
      final AiRepository repository = _repository(adapter);
      await repository
          .sendChatMessage(
            modelId: 'm1',
            history: <AiChatMessage>[
              _msg('u1', AiMessageRole.user, 'مرحبا'),
              _msg('a1', AiMessageRole.assistant, '   \n '),
              _msg('u2', AiMessageRole.user, 'سؤال ثاني'),
            ],
          )
          .toList();
      expect(
        adapter.lastSentMessages,
        <String>['user:مرحبا', 'user:سؤال ثاني'],
      );
    });

    test('a failed assistant turn with partial content is not sent',
        () async {
      // A stream that dies mid-reply leaves the accumulated partial
      // text in the bubble with hasError: true. It is not a complete
      // reply and must never be sent as one.
      final _CapturingSseAdapter adapter = _CapturingSseAdapter();
      final AiRepository repository = _repository(adapter);
      await repository
          .sendChatMessage(
            modelId: 'm1',
            history: <AiChatMessage>[
              _msg('u1', AiMessageRole.user, 'مرحبا'),
              _msg('a1', AiMessageRole.assistant, 'مرح', hasError: true),
              _msg('u2', AiMessageRole.user, 'سؤال ثاني'),
            ],
          )
          .toList();
      expect(
        adapter.lastSentMessages,
        <String>['user:مرحبا', 'user:سؤال ثاني'],
      );
    });

    test('a still-streaming placeholder is not sent as a complete turn',
        () async {
      // A placeholder left streaming (e.g. a send interrupted by a
      // kill, or two sends interleaving) holds partial text at most —
      // never a complete reply.
      final _CapturingSseAdapter adapter = _CapturingSseAdapter();
      final AiRepository repository = _repository(adapter);
      await repository
          .sendChatMessage(
            modelId: 'm1',
            history: <AiChatMessage>[
              _msg('u1', AiMessageRole.user, 'مرحبا'),
              _msg('a1', AiMessageRole.assistant, 'مرح', isStreaming: true),
              _msg('u2', AiMessageRole.user, 'سؤال ثاني'),
            ],
          )
          .toList();
      expect(
        adapter.lastSentMessages,
        <String>['user:مرحبا', 'user:سؤال ثاني'],
      );
    });

    test('a clean history is sent exactly as-is (no regression)', () async {
      final _CapturingSseAdapter adapter = _CapturingSseAdapter();
      final AiRepository repository = _repository(adapter);
      await repository
          .sendChatMessage(
            modelId: 'm1',
            history: <AiChatMessage>[
              _msg('u1', AiMessageRole.user, 'مرحبا'),
              _msg('a1', AiMessageRole.assistant, 'أهلاً، كيف أقدر أساعدك؟'),
              _msg('u2', AiMessageRole.user, 'سؤال ثاني'),
            ],
          )
          .toList();
      expect(
        adapter.lastSentMessages,
        <String>[
          'user:مرحبا',
          'assistant:أهلاً، كيف أقدر أساعدك؟',
          'user:سؤال ثاني',
        ],
      );
    });
  });

  group('provider: sendMessage and editAndResend send a clean history',
      () {
    test('a new message after a failure does not resend the failed turn',
        () async {
      final _RecordingFakeAiRepository repository =
          _RecordingFakeAiRepository()..nextError = _providerDown;
      final AiChatNotifier notifier = AiChatNotifier(repository);
      addTearDown(notifier.dispose);

      await notifier.sendMessage(content: 'مرحبا', modelId: 'm1');
      // The failed turn is still on screen…
      expect(notifier.state.length, 2);
      expect(notifier.state[1].hasError, isTrue);
      expect(notifier.state[1].content, isEmpty);

      // …but the next send must not carry it to the server.
      await notifier.sendMessage(content: 'كيف الحال؟', modelId: 'm1');
      expect(repository.sentHistories.length, 2);
      expect(
        _pairs(repository.sentHistories[1]),
        <String>['user:مرحبا', 'user:كيف الحال؟'],
      );
    });

    test('editAndResend after two failures sends a clean history',
        () async {
      // The retry path truncates to before the retried prompt, so a
      // SINGLE trailing failure is already clean — the poison survives
      // when an EARLIER failure sits before the truncation point.
      final _RecordingFakeAiRepository repository =
          _RecordingFakeAiRepository()..nextError = _providerDown;
      final AiChatNotifier notifier = AiChatNotifier(repository);
      addTearDown(notifier.dispose);

      await notifier.sendMessage(content: 'مرحبا', modelId: 'm1');
      repository.nextError = _providerDown;
      await notifier.sendMessage(content: 'سؤال ثاني', modelId: 'm1');
      expect(notifier.state.length, 4);
      expect(notifier.state[1].hasError, isTrue);
      expect(notifier.state[3].hasError, isTrue);

      // Retry the second prompt: the first failed turn must not ride
      // along in the resent history.
      final String secondUserId = notifier.state[2].id;
      await notifier.editAndResend(
        messageId: secondUserId,
        content: 'سؤال ثاني',
        modelId: 'm1',
      );
      expect(repository.sentHistories.length, 3);
      expect(
        _pairs(repository.sentHistories[2]),
        <String>['user:مرحبا', 'user:سؤال ثاني'],
      );
    });

    test('retry of a single trailing failure stays clean', () async {
      final _RecordingFakeAiRepository repository =
          _RecordingFakeAiRepository()..nextError = _providerDown;
      final AiChatNotifier notifier = AiChatNotifier(repository);
      addTearDown(notifier.dispose);

      await notifier.sendMessage(content: 'مرحبا', modelId: 'm1');
      final String userId = notifier.state[0].id;
      await notifier.editAndResend(
        messageId: userId,
        content: 'مرحبا',
        modelId: 'm1',
      );
      expect(repository.sentHistories.length, 2);
      expect(
        _pairs(repository.sentHistories[1]),
        <String>['user:مرحبا'],
      );
    });

    test('a clean history is sent exactly as-is (no regression)', () async {
      final _RecordingFakeAiRepository repository =
          _RecordingFakeAiRepository()..nextReply = 'أهلاً';
      final AiChatNotifier notifier = AiChatNotifier(repository);
      addTearDown(notifier.dispose);

      await notifier.sendMessage(content: 'مرحبا', modelId: 'm1');
      await notifier.sendMessage(content: 'سؤال ثاني', modelId: 'm1');
      expect(repository.sentHistories.length, 2);
      expect(
        _pairs(repository.sentHistories[1]),
        <String>['user:مرحبا', 'assistant:أهلاً', 'user:سؤال ثاني'],
      );
    });
  });
}
