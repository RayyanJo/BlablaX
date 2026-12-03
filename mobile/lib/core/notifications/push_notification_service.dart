import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../constants/app_constants.dart';
import '../network/live_dio.dart';
import '../storage/secure_storage_service.dart';

/// Background message handler. MUST be a top-level function (the OS may
/// wake the app in a background isolate); it re-initialises Firebase in
/// that isolate. Delivered pushes are shown by the OS notification tray
/// automatically — this only logs, so a background tap can be wired to
/// navigation later without touching this handler's contract.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint('BlablaX push (background): ${message.messageId}');
}

/// Firebase Cloud Messaging (push notifications, step 4).
///
/// Lifecycle:
/// 1. [initialize] runs once from main() after [Firebase.initializeApp]:
///    requests the Android 13+ notification permission, registers the
///    background handler, and wires foreground + token-refresh listeners.
/// 2. The FCM token is sent to POST /notifications/devices (see
///    backend/src/notifications/notifications.controller.ts —
///    RegisterDeviceDto: device_id, platform 'android', push_token,
///    provider 'fcm') whenever a user is signed in: on startup, on
///    token refresh, and after every successful sign-in (via
///    [registerCurrentToken], called from AuthNotifier._persist).
/// 3. Foreground messages are shown in-app as a SnackBar through the
///    root [ScaffoldMessenger] key, so they surface without another
///    notification plugin.
///
/// Everything here is best-effort and never throws: a missing
/// google-services.json, a denied permission, or a failed registration
/// must never break startup or sign-in.
class PushNotificationService {
  PushNotificationService._();

  static bool _initialized = false;

  /// True once Firebase initialised successfully. False on builds
  /// without google-services.json (local runs before the file exists),
  /// where push is simply unavailable.
  static bool get isAvailable => _initialized;

  /// One-time setup. Call after [Firebase.initializeApp] in main().
  static Future<void> initialize() async {
    if (_initialized) return;
    try {
      // Android 13+: shows the runtime notification-permission dialog
      // (POST_NOTIFICATIONS is declared in AndroidManifest.xml).
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      FirebaseMessaging.onBackgroundMessage(
        firebaseMessagingBackgroundHandler,
      );
      FirebaseMessaging.onMessage.listen(_showForegroundMessage);
      FirebaseMessaging.instance.onTokenRefresh.listen(
        (_) => unawaited(registerCurrentToken()),
      );
      _initialized = true;
      await registerCurrentToken();
    } catch (e) {
      debugPrint('BlablaX push unavailable: $e');
    }
  }

  /// Sends the current FCM token to POST /notifications/devices.
  /// No-op when Firebase is unavailable or nobody is signed in (the
  /// endpoint requires a JWT, and buildLiveDio only attaches a token
  /// when one is stored).
  static Future<void> registerCurrentToken() async {
    if (!_initialized) return;
    try {
      final storage = SecureStorageService();
      if (await storage.readAccessToken() == null) return;
      final String? token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) return;
      final String deviceId = await _deviceId(storage);
      final dio = buildLiveDio(secureStorage: storage);
      await dio.post(
        '/notifications/devices',
        data: buildRegisterDevicePayload(
          deviceId: deviceId,
          pushToken: token,
        ),
      );
      debugPrint('BlablaX push: device registered');
    } catch (e) {
      // Registration is best-effort (offline, cold-starting backend):
      // the next startup / token refresh retries it.
      debugPrint('BlablaX push registration failed: $e');
    }
  }

  /// Stable per-install device id, generated once and kept in secure
  /// storage. The backend stores only a hash of the push token; the
  /// device id lets the user unregister this install later.
  static Future<String> _deviceId(SecureStorageService storage) async {
    final String? saved =
        await storage.readValue(StorageKeys.deviceId);
    if (saved != null && saved.isNotEmpty) return saved;
    final String id = const Uuid().v4();
    await storage.writeValue(StorageKeys.deviceId, id);
    return id;
  }

  static void _showForegroundMessage(RemoteMessage message) {
    final String? title = message.notification?.title;
    final String? body = message.notification?.body;
    if ((title == null || title.isEmpty) &&
        (body == null || body.isEmpty)) {
      return;
    }
    final messenger = rootScaffoldMessengerKey.currentState;
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          [if (title != null) title, if (body != null) body].join('\n'),
        ),
        duration: const Duration(seconds: 5),
      ),
    );
  }
}

/// Exact request body for POST /notifications/devices
/// (RegisterDeviceDto). Pure so it can be unit-tested without Firebase.
Map<String, String> buildRegisterDevicePayload({
  required String deviceId,
  required String pushToken,
}) {
  return <String, String>{
    'device_id': deviceId,
    'platform': 'android',
    'push_token': pushToken,
    'provider': 'fcm',
  };
}

/// Root ScaffoldMessenger key, so code without a BuildContext (the
/// foreground push listener) can show a SnackBar. Wired into
/// MaterialApp.router in app.dart.
final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();
