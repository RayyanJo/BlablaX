// BlablaX — Conversation Memory repository.
//
// Implements the memory API contract verbatim (no invented endpoints):
// - POST /memory/imports (multipart `file` + confirmRights=true)
// - GET /memory/imports, DELETE /memory/imports/:id
// - POST /memory/ask {importId?, conversationId?, question}
// - POST /conversations/:id/memory-opt-in {enabled}
// - GET/POST /conversations/:id/decisions, PATCH/DELETE /memory/decisions/:id
// - POST /conversations/:id/guest-link {expiresInDays?},
//   DELETE /memory/guest-links/:id — the returned `url` is used
//   verbatim (it carries the /api/v1 prefix:
//   https://blablax-we.onrender.com/api/v1/guest/<token>) and the
//   returned `id` is what DELETE needs.
//
// Errors surface the server's message via [AppException] — never a fake
// result. A corrupt WhatsApp export surfaces as the server's 4xx message
// (e.g. "could not parse"), shown honestly by the UI.

import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'package:blablax/core/errors/app_exceptions.dart';
import '../models/memory_models.dart';

/// A picked .txt file, ready to upload. Kept tiny so tests can fake the
/// picker without platform channels.
class MemoryImportFile {
  const MemoryImportFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

abstract class MemoryRepository {
  Future<MemoryImportResult> importWhatsApp({
    required MemoryImportFile file,
    required bool confirmRights,
  });

  Future<List<MemoryImport>> listImports();

  Future<void> deleteImport(String importId);

  Future<MemoryAskAnswer> ask({
    String? importId,
    String? conversationId,
    required String question,
  });

  Future<bool> setMemoryOptIn({
    required String conversationId,
    required bool enabled,
  });

  Future<List<MemoryDecision>> listDecisions(String conversationId);

  /// Runs the server-side extraction for a conversation
  /// (`POST /conversations/:id/decisions/extract`) and returns the
  /// extracted decisions. It shares the daily cap and requires
  /// memory opt-in — a 4xx surfaces as an [AppException] for the UI
  /// to report honestly. `GET decisions` only displays the stored
  /// board and must never be used as the extraction call.
  Future<List<MemoryDecision>> extractDecisions(String conversationId);

  Future<MemoryDecision> createDecision({
    required String conversationId,
    required String text,
    required String kind,
    DateTime? dueAt,
  });

  Future<MemoryDecision> updateDecision({
    required String decisionId,
    required String text,
    required String kind,
    DateTime? dueAt,
  });

  Future<void> deleteDecision(String decisionId);

  Future<GuestLink> createGuestLink({
    required String conversationId,
    int? expiresInDays,
  });

  Future<void> revokeGuestLink(String linkId);
}

class MemoryRepositoryImpl implements MemoryRepository {
  MemoryRepositoryImpl(this._dio);

  final Dio _dio;

  @override
  Future<MemoryImportResult> importWhatsApp({
    required MemoryImportFile file,
    required bool confirmRights,
  }) async {
    try {
      final FormData form = FormData.fromMap(<String, dynamic>{
        'file': MultipartFile.fromBytes(
          file.bytes,
          filename: file.name,
        ),
        // The contract sends confirmRights as a form field.
        'confirmRights': confirmRights.toString(),
      });
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/memory/imports',
        data: form,
      );
      return MemoryImportResult.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<List<MemoryImport>> listImports() async {
    try {
      final Response<List<dynamic>> res =
          await _dio.get<List<dynamic>>('/memory/imports');
      final List<dynamic> data = res.data ?? const <dynamic>[];
      return data
          .whereType<Map<String, dynamic>>()
          .map(MemoryImport.fromJson)
          .where((MemoryImport i) => i.id.isNotEmpty)
          .toList();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<void> deleteImport(String importId) async {
    try {
      await _dio.delete<void>('/memory/imports/$importId');
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<MemoryAskAnswer> ask({
    String? importId,
    String? conversationId,
    required String question,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/memory/ask',
        data: <String, dynamic>{
          if (importId != null) 'importId': importId,
          if (conversationId != null) 'conversationId': conversationId,
          'question': question,
        },
      );
      return MemoryAskAnswer.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<bool> setMemoryOptIn({
    required String conversationId,
    required bool enabled,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/conversations/$conversationId/memory-opt-in',
        data: <String, dynamic>{'enabled': enabled},
      );
      return (res.data?['enabled'] as bool?) ?? enabled;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<List<MemoryDecision>> listDecisions(String conversationId) async {
    try {
      final Response<List<dynamic>> res = await _dio
          .get<List<dynamic>>('/conversations/$conversationId/decisions');
      final List<dynamic> data = res.data ?? const <dynamic>[];
      return data
          .whereType<Map<String, dynamic>>()
          .map(MemoryDecision.fromJson)
          .where((MemoryDecision d) => d.id.isNotEmpty)
          .toList();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<List<MemoryDecision>> extractDecisions(String conversationId) async {
    try {
      final Response<List<dynamic>> res = await _dio.post<List<dynamic>>(
        '/conversations/$conversationId/decisions/extract',
      );
      final List<dynamic> data = res.data ?? const <dynamic>[];
      return data
          .whereType<Map<String, dynamic>>()
          .map(MemoryDecision.fromJson)
          .where((MemoryDecision d) => d.id.isNotEmpty)
          .toList();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<MemoryDecision> createDecision({
    required String conversationId,
    required String text,
    required String kind,
    DateTime? dueAt,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/conversations/$conversationId/decisions',
        data: <String, dynamic>{
          'text': text,
          'kind': kind,
          if (dueAt != null) 'dueAt': dueAt.toIso8601String(),
        },
      );
      return MemoryDecision.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<MemoryDecision> updateDecision({
    required String decisionId,
    required String text,
    required String kind,
    DateTime? dueAt,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.patch<Map<String, dynamic>>(
        '/memory/decisions/$decisionId',
        data: <String, dynamic>{
          'text': text,
          'kind': kind,
          if (dueAt != null) 'dueAt': dueAt.toIso8601String(),
        },
      );
      return MemoryDecision.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<void> deleteDecision(String decisionId) async {
    try {
      await _dio.delete<void>('/memory/decisions/$decisionId');
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<GuestLink> createGuestLink({
    required String conversationId,
    int? expiresInDays,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/conversations/$conversationId/guest-link',
        data: <String, dynamic>{
          if (expiresInDays != null) 'expiresInDays': expiresInDays,
        },
      );
      return GuestLink.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<void> revokeGuestLink(String linkId) async {
    try {
      await _dio.delete<void>('/memory/guest-links/$linkId');
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  AppException _mapError(DioException e) {
    final Object? data = e.response?.data;
    Object? rawMessage;
    if (data is Map<String, dynamic>) {
      rawMessage = data['message'];
    }
    final String? serverMessage = rawMessage is List
        ? rawMessage.map((Object? v) => v.toString()).join(', ')
        : rawMessage?.toString();
    final String message =
        serverMessage ?? e.message ?? 'Something went wrong.';
    final int? status = e.response?.statusCode;
    if (status == 401 || status == 403) {
      return UnauthorizedException(message);
    }
    return AppException(message);
  }
}
