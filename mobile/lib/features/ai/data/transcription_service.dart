import 'package:dio/dio.dart';

import '../../../core/errors/app_exceptions.dart';
import '../../../core/network/api_client.dart';

/// Output style for a transcript (Council proposal 3).
/// `verbatim` shows the words as spoken (dialect included); `msa`
/// asks the backend to convert Arabic to Modern Standard Arabic and the
/// result is labelled as converted — never presented as verbatim.
enum TranscriptOutputStyle { verbatim, msa }

/// Result of POST /ai/transcribe.
class TranscriptionResult {
  const TranscriptionResult({
    required this.text,
    this.originalText,
    required this.convertedToMsa,
    this.convertedLabel,
    required this.requestedLocale,
    this.detectedLanguage,
    required this.model,
    this.lowConfidence = false,
  });

  factory TranscriptionResult.fromJson(Map<String, dynamic> json) {
    return TranscriptionResult(
      text: (json['text'] as String?) ?? '',
      originalText: json['originalText'] as String?,
      convertedToMsa: (json['convertedToMsa'] as bool?) ?? false,
      convertedLabel: json['convertedLabel'] as String?,
      requestedLocale: (json['requestedLocale'] as String?) ?? '',
      detectedLanguage: json['detectedLanguage'] as String?,
      model: (json['model'] as String?) ?? '',
      lowConfidence: (json['lowConfidence'] as bool?) ?? false,
    );
  }

  /// The text to display. Verbatim unless [convertedToMsa] is true.
  final String text;

  /// The verbatim transcript, present only when [convertedToMsa] is true.
  final String? originalText;

  /// True only when [text] is the MSA conversion.
  final bool convertedToMsa;

  /// Shown next to converted text so it is never mistaken for verbatim.
  final String? convertedLabel;

  /// BCP-47 tag the user picked ('' for auto-detect).
  final String requestedLocale;
  final String? detectedLanguage;
  final String model;

  /// True when Whisper's own confidence says the transcript is
  /// unreliable (hallucination on rumble / non-speech, diagnosed
  /// 2026-12-09). The text is still shown, but with a warning.
  final bool lowConfidence;
}

/// Client for POST /ai/transcribe (multipart audio upload).
///
/// Uses the shared [ApiClient] Dio instance (JWT from secure storage).
/// The audio file is sent as multipart/form-data; the server forwards it
/// to Groq Whisper and returns the transcript. Nothing is faked: a
/// missing server key surfaces as a [ServerException] with the backend's
/// clear message.
///
/// [audioPath] is usually a local file — but for a voice note that was
/// synced from the server, `Message.mediaUrl` is a remote presigned
/// URL, not a file. Passing such a URL to `MultipartFile.fromFile`
/// used to throw (no local file exists at that path), so transcribing
/// any received voice note always failed. Remote URLs are therefore
/// downloaded first and uploaded from bytes; only a genuinely local
/// path goes through `fromFile`.
class TranscriptionService {
  TranscriptionService({ApiClient? api, Dio? downloadDio})
      : _api = api ?? ApiClient(),
        _downloadDio = downloadDio;

  final ApiClient _api;

  /// Bare Dio for downloading remote audio (overridden in tests).
  /// Deliberately NOT the API client's Dio — see [_audioPart].
  final Dio? _downloadDio;

  Future<TranscriptionResult> transcribe({
    required String audioPath,
    required String languageId,
    required TranscriptOutputStyle outputStyle,
  }) async {
    try {
      final MultipartFile audioPart = await _audioPart(audioPath);
      final FormData formData = FormData.fromMap(<String, dynamic>{
        'audio': audioPart,
        'language': languageId,
        'outputStyle': outputStyle.name,
      });
      final Response<Map<String, dynamic>> res =
          await _api.dio.post<Map<String, dynamic>>(
        '/ai/transcribe',
        data: formData,
        options: Options(contentType: 'multipart/form-data'),
      );
      return TranscriptionResult.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      final int? status = e.response?.statusCode;
      final Object? data = e.response?.data;
      final String message = data is Map<String, dynamic>
          ? (data['message'] as String? ?? 'Transcription failed.')
          : 'Transcription failed.';
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.connectionError) {
        throw const NetworkException(
          'Could not reach the server. Check your connection and try again.',
          code: 'network_error',
        );
      }
      if (status == 401) {
        throw UnauthorizedException(message, code: 'unauthorized');
      }
      if (status == 429) {
        throw AppException(message, code: 'transcribe_daily_cap');
      }
      if (status != null && status >= 400 && status < 500) {
        throw ValidationException(message, code: 'validation_error');
      }
      throw ServerException(message, code: 'server_error', statusCode: status);
    }
  }

  /// Builds the multipart `audio` part for [audioPath].
  ///
  /// Remote (`http(s)`) paths are downloaded first — `MultipartFile`
  /// needs bytes or a local file, never a URL. The download uses a
  /// bare Dio instance, NOT the shared API client: the client's auth
  /// interceptor would attach the JWT `Authorization` header to the
  /// B2 presigned URL, and S3 rejects requests carrying both a
  /// presigned signature and an `Authorization` header ("Only one
  /// auth mechanism allowed"). The filename keeps its original
  /// extension so the server (and Whisper behind it) can detect the
  /// container; an unknown extension falls back to `voice-note.m4a`,
  /// the format the recorder writes.
  Future<MultipartFile> _audioPart(String audioPath) async {
    final String filename = _audioFilename(audioPath);
    if (audioPath.startsWith('http://') || audioPath.startsWith('https://')) {
      try {
        final Response<List<int>> res = await (_downloadDio ??
                Dio(
                  BaseOptions(
                    connectTimeout: const Duration(seconds: 30),
                    receiveTimeout: const Duration(seconds: 60),
                  ),
                ))
            .get<List<int>>(
          audioPath,
          options: Options(responseType: ResponseType.bytes),
        );
        final List<int>? bytes = res.data;
        if (bytes == null || bytes.isEmpty) {
          throw const NetworkException(
            'Could not download this voice note. Check your connection and try again.',
            code: 'network_error',
          );
        }
        return MultipartFile.fromBytes(
          bytes,
          filename: filename,
          contentType: DioMediaType.parse(_contentTypeFor(filename)),
        );
      } on DioException {
        throw const NetworkException(
          'Could not download this voice note. Check your connection and try again.',
          code: 'network_error',
        );
      }
    }
    return MultipartFile.fromFile(
      audioPath,
      filename: filename,
      contentType: DioMediaType.parse(_contentTypeFor(filename)),
    );
  }

  /// Filename for the upload: the last path segment, with any query
  /// string stripped (presigned URLs carry one). Falls back to the
  /// recorder's format when nothing usable remains.
  String _audioFilename(String audioPath) {
    final String withoutQuery = audioPath.split('?').first;
    final String last = withoutQuery.split('/').last;
    if (last.isEmpty || !last.contains('.')) return 'voice-note.m4a';
    return last;
  }

  /// Explicit MIME type by extension (Dio's own lookup maps `.m4a` to
  /// `audio/mp4`; either is accepted by the server, but an explicit
  /// value keeps the upload deterministic across Dio versions).
  String _contentTypeFor(String filename) {
    final String ext = filename.split('.').last.toLowerCase();
    return switch (ext) {
      'm4a' => 'audio/m4a',
      'mp3' => 'audio/mpeg',
      'wav' => 'audio/wav',
      'ogg' => 'audio/ogg',
      'aac' => 'audio/aac',
      'flac' => 'audio/flac',
      'mp4' => 'audio/mp4',
      _ => 'application/octet-stream',
    };
  }
}
