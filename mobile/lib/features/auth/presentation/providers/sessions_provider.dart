import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/active_session.dart';
import 'auth_provider.dart';

/// The user's active login sessions (`GET /auth/sessions` —
/// reliability round, item 11). The backend caps sessions at 5 and
/// ends the oldest automatically when a new sign-in exceeds the cap.
final sessionsProvider =
    AsyncNotifierProvider<SessionsNotifier, List<ActiveSession>>(
  SessionsNotifier.new,
);

class SessionsNotifier extends AsyncNotifier<List<ActiveSession>> {
  @override
  Future<List<ActiveSession>> build() async {
    return ref.watch(authRepositoryProvider).listSessions();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(authRepositoryProvider).listSessions(),
    );
  }

  /// Revokes one session, then reloads the list from the server so the
  /// screen always shows the true server state. Revoking the current
  /// session is a 400 from the backend — the UI offers no End button
  /// for it, but the error is still rethrown here for the UI to report.
  Future<void> revoke(String sessionId) async {
    await ref.read(authRepositoryProvider).revokeSession(sessionId);
    await refresh();
  }
}
