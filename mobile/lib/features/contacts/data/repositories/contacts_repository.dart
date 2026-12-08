import 'package:dio/dio.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import '../models/public_profile.dart';

/// Friend-adding repository: the two contract endpoints.
///
/// - `GET /users/:id/public` → [PublicProfile] (no email/phone ever).
/// - `POST /conversations/dm` `{userId}` → the DM conversation,
///   idempotent: returns the existing DM when one already exists.
///
/// Both endpoints are proven live (round 1) — the old-endpoint
/// fallbacks (`GET /users/:id`, `POST /conversations {type:'dm'}`)
/// were removed. A 404 means "unknown user" and surfaces as
/// [ContactNotFoundException], never as a fake profile or conversation.
abstract class ContactsRepository {
  Future<PublicProfile> getPublicProfile(String userId);

  Future<Conversation> createDm(String userId);
}

/// Thrown when the server has no user with the given id (404 on the
/// contract endpoint). Callers show an honest "user not found" message
/// for this, not a generic error.
class ContactNotFoundException extends AppException {
  const ContactNotFoundException(super.message, {super.code});
}

class ContactsRepositoryImpl implements ContactsRepository {
  ContactsRepositoryImpl(this._dio);

  final Dio _dio;

  @override
  Future<PublicProfile> getPublicProfile(String userId) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.get<Map<String, dynamic>>('/users/$userId/public');
      return PublicProfile.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<Conversation> createDm(String userId) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/conversations/dm',
        data: <String, dynamic>{'userId': userId},
      );
      return Conversation.fromJson(res.data ?? <String, dynamic>{});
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
    if (status == 404) {
      return const ContactNotFoundException(
        'User not found.',
        code: 'user_not_found',
      );
    }
    if (status == 401 || status == 403) {
      return UnauthorizedException(message);
    }
    return AppException(message);
  }
}
