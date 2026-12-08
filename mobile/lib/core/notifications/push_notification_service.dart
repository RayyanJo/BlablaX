import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../constants/app_constants.dart';
import '../network/live_dio.dart';
import '../storage/secure_storage_service.dart';
import 'foreground_push_banner.dart';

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
/// 3. Foreground messages are shown in-app as a heads-up banner sliding
///    in from the top (see [_showForegroundMessage]), so they surface
///    without another notification plugin. Tapping the banner opens the
///    conversation when the payload carries a conversationId (via
///    [onOpenConversation], wired in main.dart); a banner is never shown
///    for the conversation currently open on screen (see
///    [shouldSuppressForegroundPush]).
/// 4. Tapping a *system* notification (background or terminated launch)
///    opens the same conversation: [FirebaseMessaging.onMessageOpenedApp]
///    routes immediately via [handleNotificationTap], and
///    [FirebaseMessaging.getInitialMessage] is stashed until the router
///    is attached ([handleTerminatedLaunchMessage] /
///    [deliverPendingNotificationTap], drained from main.dart after the
///    first frame). A tap with no conversationId just opens the app.
///
/// Everything here is best-effort and never throws: a missing
/// google-services.json, a denied permission, or a failed registration
/// must never break startup or sign-in.
class PushNotificationService {
  PushNotificationService._();

  static bool _initialized = false;

  /// Conversation id of the chat currently open on screen, or null when
  /// no chat is open. Set by [ChatScreen] on open, cleared (only when it
  /// still matches) on dispose. A foreground push for this conversation
  /// is suppressed — the message itself already appears live in the open
  /// chat, so a banner would be noise.
  static String? _openConversationId;

  /// Conversation id from a notification tap that launched the app from
  /// terminated state, stashed until the router is attached (see
  /// [handleTerminatedLaunchMessage] / [deliverPendingNotificationTap]).
  static String? _pendingTapConversationId;

  /// Test seam / wiring point: called when the user taps a foreground
  /// banner that carries a conversation id. Wired in main.dart to the
  /// app router (`push('/chat/:id')`); null in tests unless set.
  static void Function(String conversationId)? onOpenConversation;

  /// Opens the conversation a tapped system notification belongs to —
  /// the same destination as the in-app banner tap. A tap with no
  /// conversation id does nothing: the app simply opens as today.
  /// Called for background taps ([FirebaseMessaging.onMessageOpenedApp],
  /// wired in [initialize]); the terminated-launch tap goes through
  /// [handleTerminatedLaunchMessage] instead because the router is not
  /// attached yet when [initialize] runs.
  static void handleNotificationTap(RemoteMessage message) {
    final String? conversationId = pushConversationId(message.data);
    if (conversationId == null) return;
    onOpenConversation?.call(conversationId);
  }

  /// Stashes a tap that launched the app from terminated state
  /// ([FirebaseMessaging.getInitialMessage], read in [initialize]):
  /// the router is not attached yet, so navigation is deferred until
  /// [deliverPendingNotificationTap] runs after the first frame (see
  /// main.dart). A tap with no conversation id is ignored — the app
  /// opens as today.
  static void handleTerminatedLaunchMessage(RemoteMessage? message) {
    if (message == null) return;
    final String? conversationId = pushConversationId(message.data);
    if (conversationId == null) return;
    _pendingTapConversationId = conversationId;
  }

  /// Navigates to the conversation stashed by
  /// [handleTerminatedLaunchMessage], if any. No-op when nothing was
  /// stashed or the tap carried no conversation id. Consumes the stash,
  /// so calling it twice navigates at most once.
  static void deliverPendingNotificationTap() {
    final String? conversationId = _pendingTapConversationId;
    _pendingTapConversationId = null;
    if (conversationId == null) return;
    onOpenConversation?.call(conversationId);
  }

  static void setOpenConversation(String conversationId) {
    _openConversationId = conversationId;
  }

  static void clearOpenConversation(String conversationId) {
    if (_openConversationId == conversationId) _openConversationId = null;
  }

  /// Currently inserted foreground banner, if any (at most one at a time).
  static OverlayEntry? _bannerEntry;
  static Timer? _bannerTimer;

  /// Dismisses the foreground banner, if one is showing.
  static void dismissForegroundBanner() {
    _bannerTimer?.cancel();
    _bannerTimer = null;
    _bannerEntry?.remove();
    _bannerEntry = null;
  }

  @visibleForTesting
  static void resetForTest() {
    dismissForegroundBanner();
    _openConversationId = null;
    _pendingTapConversationId = null;
    onOpenConversation = null;
  }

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
      FirebaseMessaging.onMessage.listen(showForegroundMessage);
      // Tapping a system notification opens its conversation (same
      // destination as the in-app banner tap). Background taps route
      // immediately; a tap that launched the app from terminated state
      // is stashed below until the router is attached (main.dart drains
      // it after the first frame).
      FirebaseMessaging.onMessageOpenedApp.listen(handleNotificationTap);
      FirebaseMessaging.instance.onTokenRefresh.listen(
        (_) => unawaited(registerCurrentToken()),
      );
      _initialized = true;
      handleTerminatedLaunchMessage(
        await FirebaseMessaging.instance.getInitialMessage(),
      );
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

  /// Unregisters this install from push (`DELETE
  /// /notifications/devices/:deviceId`, 204). The server then has no
  /// token for this device, so no push is ever sent to it — this is
  /// what makes the Settings "Push notifications" OFF switch real
  /// instead of decorative. Re-enable with [registerCurrentToken].
  /// Best-effort and never throws: a failed unregister must not break
  /// the Settings screen.
  static Future<void> unregisterCurrentDevice() async {
    if (!_initialized) return;
    try {
      final storage = SecureStorageService();
      final String? deviceId =
          await storage.readValue(StorageKeys.deviceId);
      if (deviceId == null || deviceId.isEmpty) return;
      final dio = buildLiveDio(secureStorage: storage);
      await dio.delete('/notifications/devices/$deviceId');
      debugPrint('BlablaX push: device unregistered');
    } catch (e) {
      debugPrint('BlablaX push unregistration failed: $e');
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

  /// Shows a foreground push as a heads-up banner sliding in from the
  /// top of the screen (never a bottom SnackBar). Public so widget tests
  /// can drive it with a constructed [RemoteMessage].
  ///
  /// Suppressed when the message belongs to the conversation currently
  /// open on screen (the message already appears live there). Tapping
  /// the banner opens the conversation when the payload carries a
  /// conversationId; without one it just dismisses. The background push
  /// path is untouched — the OS notification tray already shows those
  /// at the top.
  static void showForegroundMessage(RemoteMessage message) {
    final String title = message.notification?.title ?? '';
    final String body = message.notification?.body ?? '';
    if (title.isEmpty && body.isEmpty) return;
    final String? conversationId = pushConversationId(message.data);
    if (shouldSuppressForegroundPush(
      conversationId: conversationId,
      openConversationId: _openConversationId,
    )) {
      return;
    }
    final OverlayState? overlay = rootOverlayKey.currentState;
    if (overlay == null) {
      // No root overlay yet (e.g. before the first frame): nothing to
      // show the banner in. The message itself still arrives through
      // the normal channels.
      debugPrint('BlablaX push: no overlay to show foreground banner');
      return;
    }
    dismissForegroundBanner();
    _bannerEntry = OverlayEntry(
      builder: (BuildContext bannerContext) {
        return TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          builder:
              (BuildContext context, double value, Widget? child) {
            return Transform.translate(
              offset: Offset(0, (value - 1) * 80),
              child: Opacity(opacity: value, child: child),
            );
          },
          child: ForegroundPushBanner(
            title: title.isEmpty ? 'BlablaX' : title,
            body: body,
            onTap: () {
              dismissForegroundBanner();
              final String? id = conversationId;
              if (id != null && id.isNotEmpty) {
                onOpenConversation?.call(id);
              }
            },
            onDismiss: dismissForegroundBanner,
          ),
        );
      },
    );
    overlay.insert(_bannerEntry!);
    _bannerTimer = Timer(
      const Duration(seconds: 5),
      dismissForegroundBanner,
    );
  }
}

/// Conversation id carried by a push payload, if any. The backend sends
/// `data: { conversationId, messageId, type: 'message' }` for message
/// pushes (see backend/src/notifications/notifications.service.ts).
/// Pure so it can be unit-tested without Firebase.
String? pushConversationId(Map<String, dynamic> data) {
  final Object? value = data['conversationId'];
  if (value is String && value.isNotEmpty) return value;
  return null;
}

/// True when a foreground push for [conversationId] must NOT be shown
/// because that conversation is already open on screen — the message
/// itself appears live there. A push with no conversation id is never
/// suppressed (it may not be a chat message at all).
bool shouldSuppressForegroundPush({
  required String? conversationId,
  required String? openConversationId,
}) {
  return conversationId != null &&
      conversationId.isNotEmpty &&
      conversationId == openConversationId;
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
/// foreground push listener) can reach the overlay to show a banner.
/// Wired into MaterialApp.router in app.dart.
///
/// Root overlay key: the app has no overlay above the Navigator by
/// default (the only one is inside it), so app.dart wraps the Router in
/// an [Overlay] with this key. Foreground push banners are inserted
/// there, which puts them above the app bar, sliding in from the top
/// like a system notification.
final GlobalKey<OverlayState> rootOverlayKey = GlobalKey<OverlayState>();
final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();
