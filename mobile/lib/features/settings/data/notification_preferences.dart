import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:blablax/core/network/live_dio.dart';

/// Notification preferences, wired to the real backend contract
/// (`backend/src/notifications/notifications.controller.ts`):
///
/// - `GET /notifications/preferences` → `{messages, calls, mentions,
///   groups, channels, marketing, quiet_hours}` (defaults all true
///   except `marketing: false`).
/// - `PATCH /notifications/preferences` with the fields to change.
///
/// The backend gates the PUSH only (the in-app notification record is
/// created regardless): `messages` covers DM pushes, `groups` covers
/// group/channel pushes. There is NO global push on/off in the
/// preferences — the master "Push notifications" switch instead
/// registers/unregisters this device (`POST/DELETE
/// /notifications/devices/:deviceId`, see
/// [PushNotificationService.registerCurrentToken] /
/// `unregisterCurrentDevice`), which is what actually stops pushes
/// from arriving on this device at all.
class NotificationPreferences {
  const NotificationPreferences({
    required this.messages,
    required this.groups,
    required this.calls,
    required this.mentions,
  });

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) {
    return NotificationPreferences(
      messages: json['messages'] as bool? ?? true,
      groups: json['groups'] as bool? ?? true,
      calls: json['calls'] as bool? ?? true,
      mentions: json['mentions'] as bool? ?? true,
    );
  }

  /// Message pushes (DMs). Defaults true on the backend.
  final bool messages;

  /// Group / channel message pushes. Defaults true on the backend.
  final bool groups;

  final bool calls;
  final bool mentions;
}

/// Dio-backed notification preferences. Best-effort at the call site:
/// a failed load leaves the toggles at their defaults, a failed save
/// reverts the toggle and shows an honest error — never a silent lie.
class NotificationPreferencesRepository {
  NotificationPreferencesRepository(this._dio);

  final Dio _dio;

  Future<NotificationPreferences> getPreferences() async {
    final Response<Map<String, dynamic>> res =
        await _dio.get<Map<String, dynamic>>('/notifications/preferences');
    return NotificationPreferences.fromJson(
      res.data ?? <String, dynamic>{},
    );
  }

  /// Patches message-push preferences. The app's single "Message
  /// notifications" toggle drives both `messages` (DMs) and `groups`
  /// (group/channel) together, so OFF stops every new-message push.
  Future<NotificationPreferences> updateMessagePreferences({
    required bool enabled,
  }) async {
    final Response<Map<String, dynamic>> res =
        await _dio.patch<Map<String, dynamic>>(
      '/notifications/preferences',
      data: <String, dynamic>{
        'messages': enabled,
        'groups': enabled,
      },
    );
    return NotificationPreferences.fromJson(
      res.data ?? <String, dynamic>{},
    );
  }
}

final notificationPreferencesRepositoryProvider =
    Provider<NotificationPreferencesRepository>((ref) {
  return NotificationPreferencesRepository(buildLiveDio());
});
