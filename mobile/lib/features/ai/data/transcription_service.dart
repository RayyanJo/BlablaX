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
}

/// Client for POST /ai/transcribe (multipart audio upload).
///
/// Uses the shared [ApiClient] Dio instance (JWT from secure storage).
/// The audio file is sent as multipart/form-data; the server forwards it
/// to Groq Whisper and returns the transcript. Nothing is faked: a
/// missing server key surfaces as a [ServerException] with the backend's
/// clear message.
class TranscriptionService {
  TranscriptionService({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;

  Future<TranscriptionResult> transcribe({
    required String audioPath,
    required String languageId,
    required TranscriptOutputStyle outputStyle,
  }) async {
    try {
      final FormData formData = FormData.fromMap(<String, dynamic>{
        'audio': await MultipartFile.fromFile(
          audioPath,
          filename: audioPath.split('/').last,
        ),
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
}
