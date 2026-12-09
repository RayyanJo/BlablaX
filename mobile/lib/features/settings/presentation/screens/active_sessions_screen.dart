import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/core/utils/time_format.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import '../../../auth/data/models/active_session.dart';
import '../../../auth/presentation/providers/sessions_provider.dart';

/// Active sessions (reliability round, item 11): the user's logged-in
/// devices, from `GET /auth/sessions`. The current device is marked
/// "This device" and has no End button (the backend answers 400 for
/// revoking it); every other session can be ended, and the list is
/// reloaded from the server afterwards. The note at the top explains
/// the 5-session cap and the automatic oldest-first eviction.
class ActiveSessionsScreen extends ConsumerWidget {
  const ActiveSessionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<ActiveSession>> sessionsAsync =
        ref.watch(sessionsProvider);
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.activeSessions)),
      body: RefreshIndicator(
        onRefresh: () => ref.read(sessionsProvider.notifier).refresh(),
        child: sessionsAsync.when(
          loading: () => ListView(
            children: const <Widget>[
              SizedBox(height: 200),
              Center(child: CircularProgressIndicator()),
            ],
          ),
          error: (Object error, StackTrace stackTrace) => ListView(
            children: <Widget>[
              const SizedBox(height: 64),
              Icon(
                Icons.error_outline,
                size: 48,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  l10n.sessionsLoadFailed,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: FilledButton(
                  onPressed: () =>
                      ref.read(sessionsProvider.notifier).refresh(),
                  child: Text(l10n.retry),
                ),
              ),
            ],
          ),
          data: (List<ActiveSession> sessions) {
            return ListView(
              padding: const EdgeInsets.only(bottom: BlablaXSpace.xxxl),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    BlablaXSpace.screenPadding,
                    BlablaXSpace.md,
                    BlablaXSpace.screenPadding,
                    BlablaXSpace.sm,
                  ),
                  child: Text(
                    l10n.activeSessionsNote,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (sessions.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: Text(l10n.sessionsEmpty)),
                  )
                else
                  ...sessions.map(
                    (ActiveSession session) => _SessionTile(
                      session: session,
                      onEnd: () => _confirmEnd(context, ref, session),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Confirms, then ends the session. The list reloads from the
  /// server on success; a failure (e.g. the backend's 400 for the
  /// current session) is reported honestly instead of removing the
  /// row locally.
  Future<void> _confirmEnd(
    BuildContext context,
    WidgetRef ref,
    ActiveSession session,
  ) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          content: Text(l10n.endSessionConfirm),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                l10n.endSession,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(sessionsProvider.notifier).revoke(session.id);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.sessionEnded)),
      );
    } on AppException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.sessionEndFailed)),
      );
    }
  }
}

/// One session row: device description, IP + last-used line, and
/// either a "This device" chip (current session) or an End button.
class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.session, required this.onEnd});

  final ActiveSession session;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String deviceLabel = session.userAgent.isNotEmpty
        ? session.userAgent
        : l10n.unknownDevice;
    final String? lastUsedLabel = _formatLastUsed(session.lastUsedAt, l10n);
    final List<String> details = <String>[
      if (session.ip.isNotEmpty) session.ip,
      if (lastUsedLabel != null) lastUsedLabel,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        BlablaXSpace.screenPadding,
        0,
        BlablaXSpace.screenPadding,
        BlablaXSpace.sm,
      ),
      child: Card(
        child: ListTile(
          leading: const Icon(Icons.devices_outlined),
          title: Text(deviceLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: details.isEmpty
              ? null
              : Text(details.join(' · '), maxLines: 2),
          trailing: session.current
              ? Chip(
                  label: Text(l10n.thisDevice),
                  visualDensity: VisualDensity.compact,
                )
              : TextButton(
                  onPressed: onEnd,
                  child: Text(l10n.endSession),
                ),
        ),
      ),
    );
  }

  /// "Last used 14:32" for today, "Last used 3/12/2026" for older
  /// sessions. Null when the server sent no usable timestamp — the
  /// row then shows no last-used line rather than a made-up date.
  String? _formatLastUsed(DateTime? at, AppLocalizations l10n) {
    if (at == null) return null;
    final DateTime local = at.toLocal();
    final DateTime now = DateTime.now();
    final String when = local.year == now.year &&
            local.month == now.month &&
            local.day == now.day
        ? formatTimeOfDay(local)
        : '${local.day}/${local.month}/${local.year}';
    return l10n.lastUsed(when);
  }
}
