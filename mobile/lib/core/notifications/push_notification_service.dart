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
///    [FirebaseMessaging.getInitialMessage] is stashed until the app is
///    ready to land on the chat ([handleTerminatedLaunchMessage] /
///    [deliverPendingNotificationTapIfReady], drained from main.dart).
///    The drain waits until the user is signed in AND the router has
///    moved past the splash screen: draining earlier pushes
///    `/chat/:id` while `authState` is still false, the router's
///    redirect sends it to `/login`, and the stash is consumed — the
///    tap destination is lost forever (Ibrahim, 2026-12-09). A tap
///    with no conversationId just opens the app. When the payload
///    carries a messageId, the tap also passes it so the chat can
///    scroll to that message (`?messageId=`, same as the Starred hub).
/// 5. A push is suppressed for a conversation ONLY while the app is in
///    the foreground AND that conversation is on screen (see
///    [shouldSuppressForegroundPush]). Backgrounding the app leaves
///    the conversation's socket room (ChatScreen's lifecycle hook),
///    so the server stops treating the user as "viewing" it and sends
///    the system notification even when the chat was left open.
///
/// Everything here is best-effort and never throws: a missing
/// google-services.json, a denied permission, or a failed registration
/// must never break startup or sign-in.
class PushNotificationService {
  PushNotificationService._();

  static bool _initialized = false;

  /// Conversation id of the chat currently open on screen, or null when
  /// no chat is open. Set by [ChatScreen] on open, cleared (only when it
  /// still matches) on dispose — and when the app backgrounds, so the
  /// foreground-push suppression below applies only while the app is
  /// actually in the foreground with that chat on screen. A foreground
  /// push for this conversation is suppressed — the message itself
  /// already appears live in the open chat, so a banner would be noise.
  static String? _openConversationId;

  /// Conversation id from a notification tap that launched the app from
  /// terminated state, stashed until the app is ready to land on the
  /// chat (see [deliverPendingNotificationTapIfReady]).
  static String? _pendingTapConversationId;

  /// Message id from the same terminated-launch tap, if the payload
  /// carried one — passed through on delivery so the chat can scroll
  /// to the tapped message.
  static String? _pendingTapMessageId;

  /// Whether a terminated-launch tap is still waiting to be delivered.
  static bool get hasPendingNotificationTap =>
      _pendingTapConversationId != null;

  /// The conversation currently open on screen, if any. Test seam for
  /// the background-suppression rule: backgrounding the app must clear
  /// it (see ChatScreen's lifecycle hook), foregrounding must restore
  /// it — the banner itself cannot be observed while the test binding
  /// reports `paused` (overlay inserts made then do not build until
  /// the lifecycle returns to `resumed`).
  @visibleForTesting
  static String? get openConversationId => _openConversationId;

  /// Test seam / wiring point: called when the user taps a foreground
  /// banner or a system notification that carries a conversation id.
  /// Wired in main.dart to the app router (`push('/chat/:id')`, with
  /// `?messageId=` when the payload carried one); null in tests
  /// unless set.
  static void Function(String conversationId, String? messageId)?
      onOpenConversation;

  /// Opens the conversation a tapped system notification belongs to —
  /// the same destination as the in-app banner tap. A tap with no
  /// conversation id does nothing: the app simply opens as today.
  /// Called for background taps ([FirebaseMessaging.onMessageOpenedApp],
  /// wired in [initialize]); the terminated-launch tap goes through
  /// [handleTerminatedLaunchMessage] instead because the router is not
  /// attached yet when [initialize] runs. The tapped message id is
  /// passed through when the payload carried one, so the chat can
  /// scroll to it.
  static void handleNotificationTap(RemoteMessage message) {
    final String? conversationId = pushConversationId(message.data);
    if (conversationId == null) return;
    onOpenConversation?.call(conversationId, pushMessageId(message.data));
  }

  /// Stashes a tap that launched the app from terminated state
  /// ([FirebaseMessaging.getInitialMessage], read in [initialize]):
  /// the router is not attached yet, so navigation is deferred until
  /// [deliverPendingNotificationTapIfReady] says the app can land on
  /// the chat (see main.dart). A tap with no conversation id is
  /// ignored — the app opens as today.
  static void handleTerminatedLaunchMessage(RemoteMessage? message) {
    if (message == null) return;
    final String? conversationId = pushConversationId(message.data);
    if (conversationId == null) return;
    _pendingTapConversationId = conversationId;
    _pendingTapMessageId = pushMessageId(message.data);
  }

  /// Navigates to the conversation stashed by
  /// [handleTerminatedLaunchMessage], if any. No-op when nothing was
  /// stashed or the tap carried no conversation id. Consumes the stash,
  /// so calling it twice navigates at most once. Prefer
  /// [deliverPendingNotificationTapIfReady]: calling this directly
  /// before the app is ready loses the tap to the router's login
  /// redirect (see the class docs).
  static void deliverPendingNotificationTap() {
    final String? conversationId = _pendingTapConversationId;
    final String? messageId = _pendingTapMessageId;
    _pendingTapConversationId = null;
    _pendingTapMessageId = null;
    if (conversationId == null) return;
    onOpenConversation?.call(conversationId, messageId);
  }

  /// Delivers the stashed terminated-launch tap — but only when the
  /// app can actually land on the chat: the user is signed in AND the
  /// router has moved past the splash screen. Returns true when a tap
  /// was delivered, false otherwise. A not-ready call consumes
  /// NOTHING: the stash stays put, so the next ready call still
  /// delivers it. That is the whole fix for the dead tap: the old
  /// code drained unconditionally after the first frame, while
  /// `authState` was still false and the router still at `/splash` —
  /// the redirect sent the push to `/login` and the destination was
  /// lost. The caller (main.dart) retries on every auth change and
  /// every navigation until this returns true.
  static bool deliverPendingNotificationTapIfReady({
    required bool isAuthenticated,
    required String currentLocation,
  }) {
    if (_pendingTapConversationId == null) return false;
    if (!isAuthenticated) return false;
    // Still on the splash (or the router has not settled yet): the
    // splash's own go('/') would wipe a push issued now.
    if (currentLocation.isEmpty || currentLocation == '/splash') {
      return false;
    }
    deliverPendingNotificationTap();
    return true;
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
    _pendingTapMessageId = null;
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
          // Small top strip ONLY (fix round 2, item 3): an overlay
          // entry's child is laid out with TIGHT full-screen
          // constraints (Flutter's overlay theater uses
          // BoxConstraints.tight(size), like StackFit.expand), so the
          // bare banner was stretched to fill the whole screen. The
          // Align makes the entry content-sized and top-anchored, and
          // the ConstrainedBox caps its height at a quarter of the
          // screen — the card itself stays compact (title + 2-line
          // body) with the banner's own 12 px side margins.
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight:
                    MediaQuery.of(bannerContext).size.height * 0.25,
              ),
              child: ForegroundPushBanner(
                title: title.isEmpty ? 'BlablaX' : title,
                body: body,
                onTap: () {
                  dismissForegroundBanner();
                  final String? id = conversationId;
                  if (id != null && id.isNotEmpty) {
                    onOpenConversation?.call(id, pushMessageId(message.data));
                  }
                },
                onDismiss: dismissForegroundBanner,
              ),
            ),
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

/// Message id carried by a push payload, if any. Same payload as
/// [pushConversationId]; the tap target scrolls to this message when
/// present. Pure so it can be unit-tested without Firebase.
String? pushMessageId(Map<String, dynamic> data) {
  final Object? value = data['messageId'];
  if (value is String && value.isNotEmpty) return value;
  return null;
}

/// Android notification group key for one conversation (fix round,
/// 2026-12-09): all background system notifications for the same
/// conversation must share this key so the tray bundles them under
/// one per-conversation group (WhatsApp model: one collapsed entry
/// per chat, tap opens that chat).
///
/// IMPLEMENTATION STATUS — read before assuming grouping works:
/// the group key is defined here, but the app CANNOT apply it today,
/// and this helper alone does not group anything:
///
/// - The backend sends FCM `notification` messages with no `android`
///   config at all (backend/src/notifications/fcm.provider.ts sends
///   only `{token, notification: {title, body}, data}` — no
///   `channelId`, no `tag`, no group). When the app is backgrounded
///   the OS displays such a message itself; the app never gets a
///   chance to set a group on it, and the background handler
///   ([firebaseMessagingBackgroundHandler]) cannot regroup a
///   notification the OS already posted.
/// - The FCM Admin SDK's `AndroidNotification` has no group field
///   (only `tag`, which *replaces* rather than bundles, and
///   `channelId`). Real Android grouping needs the client to build
///   the notification itself (`NotificationCompat.setGroup` + a group
///   summary), which needs data-only messages plus a local
///   notifications plugin — both are backend / dependency changes
///   outside this round (the backend is read-only here, and no
///   `flutter_local_notifications` dependency exists).
///
/// What this helper IS for: the exact contract for that follow-up.
/// When the backend switches message pushes to data-only (or adds
/// the Android config), the group key for a conversation is
/// `pushNotificationGroupKey(conversationId)` — same value the
/// client-side display path must use — and the tap destination is
/// already wired ([handleNotificationTap] routes to the conversation
/// from `data.conversationId`). Pure so it can be unit-tested.
///
/// Verified in this round (read-only, backend untouched):
/// - the sender is never pushed: `notifyNewMessage` skips
///   `recipientId == senderId` (notifications.service.ts), so no
///   sound/notification ever fires for the user's own messages;
/// - silent in the open chat: [shouldSuppressForegroundPush] already
///   suppresses the foreground banner for the open conversation, and
///   the server stops treating the user as "viewing" a conversation
///   once the app backgrounds (the socket room is left), so the
///   system notification is the only signal then;
/// - the top heads-up banner for other chats in the foreground is
///   unchanged ([showForegroundMessage]).
String pushNotificationGroupKey(String conversationId) =>
    'blablax_chat_$conversationId';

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
