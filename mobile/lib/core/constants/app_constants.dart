import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Compile-time-safe access to environment configuration.
/// Values come from `.env` (see `.env.example`); the defaults below are
/// placeholder example hosts only — no real backend URL or secret is
/// hardcoded here.
class ApiConfig {
  static String get baseUrl =>
      dotenv.maybeGet('BLABLAX_API_BASE_URL') ??
      'https://api.blablax.example';

  static String get wsUrl =>
      dotenv.maybeGet('BLABLAX_WS_URL') ?? 'wss://api.blablax.example';

  /// True only when a REAL websocket URL is configured. A missing
  /// `BLABLAX_WS_URL` (or one still pointing at the placeholder
  /// `api.blablax.example` host) is NOT a working socket: the app must
  /// never silently "connect" to the dead placeholder and leave the
  /// chat list frozen with no signal. [SocketService.connect] checks
  /// this first and reports `misconfigured` instead of dialling.
  static bool get wsConfigured {
    // dotenv is not loaded yet (tests, first run without a .env):
    // `maybeGet` would throw NotInitializedError, so treat that as
    // "not configured" instead of crashing.
    if (!dotenv.isInitialized) return false;
    final String? url = dotenv.maybeGet('BLABLAX_WS_URL');
    return url != null &&
        url.isNotEmpty &&
        !url.contains('api.blablax.example');
  }

  static String get sentryDsn => dotenv.maybeGet('SENTRY_DSN') ?? '';
}

/// Route path constants, kept in sync with [AppRouter] in
/// `lib/core/router/app_router.dart`.
class AppRoutes {
  static const String login = '/login';
  static const String register = '/register';
  static const String twoFactor = '/2fa';
  static const String home = '/';
  static const String chats = '/';
  static const String chat = '/chat/:conversationId';
  static const String aiChat = '/ai-chat';
  static const String agents = '/agents';
  static const String agentDetail = '/agents/:agentId';
  static const String call = '/call/:conversationId';
  static const String admin = '/admin';

  static String chatWith(String conversationId) => '/chat/$conversationId';
  static String agentWith(String agentId) => '/agents/$agentId';
  static String callWith(String conversationId, {bool isVideo = false}) =>
      '/call/$conversationId?video=${isVideo ? 'true' : 'false'}';
  static const String activeSessions = '/settings/sessions';
}

/// Keys used with [SecureStorageService] / SharedPreferences.
class StorageKeys {
  static const String accessToken = 'blablax_access_token';
  static const String refreshToken = 'blablax_refresh_token';
  static const String userId = 'blablax_user_id';
  // Stable per-install id for POST /notifications/devices (push, step 4).
  static const String deviceId = 'blablax_device_id';
  static const String locale = 'blablax_locale';
  static const String themeMode = 'blablax_theme_mode';
}

class Pagination {
  static const int defaultPageSize = 30;
  static const int messagesPageSize = 50;
}

/// Upload limits (bytes).
class FileLimits {
  static const int maxImageBytes = 10 * 1024 * 1024; // 10 MB
  static const int maxVideoBytes = 100 * 1024 * 1024; // 100 MB
  static const int maxDocumentBytes = 50 * 1024 * 1024; // 50 MB
  static const int maxVoiceNoteSeconds = 300; // 5 minutes
}
