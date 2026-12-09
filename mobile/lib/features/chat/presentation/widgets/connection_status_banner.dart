import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:blablax/core/network/socket_service.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import '../providers/realtime_chat.dart';

/// "Connecting…" / connection-lost banner (reliability round, item 6).
///
/// Hidden while the socket is connected, and hidden before any
/// connection was ever attempted (`disconnected` + no polling — e.g.
/// the conversation list before the first chat opens). Otherwise it
/// shows the honest state: connecting, lost (REST polling is keeping
/// the lists fresh meanwhile), failed, or not configured at all — the
/// chat list never freezes silently again.
class ConnectionStatusBanner extends ConsumerWidget {
  const ConnectionStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SocketConnectionState state =
        ref.watch(socketConnectionStateProvider);
    final bool polling = ref.watch(socketPollingProvider);
    if (state == SocketConnectionState.connected) {
      return const SizedBox.shrink();
    }
    if (state == SocketConnectionState.disconnected && !polling) {
      return const SizedBox.shrink();
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String label;
    final IconData icon;
    final bool showSpinner;
    switch (state) {
      case SocketConnectionState.connecting:
      case SocketConnectionState.reconnecting:
        label = l10n.realtimeConnecting;
        icon = Icons.sync_outlined;
        showSpinner = true;
      case SocketConnectionState.disconnected:
        label = l10n.realtimeDisconnected;
        icon = Icons.wifi_off_outlined;
        showSpinner = false;
      case SocketConnectionState.error:
        label = l10n.realtimeError;
        icon = Icons.error_outline;
        showSpinner = false;
      case SocketConnectionState.misconfigured:
        label = l10n.realtimeNotConfigured;
        icon = Icons.error_outline;
        showSpinner = false;
      case SocketConnectionState.connected:
        return const SizedBox.shrink();
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Row(
        children: <Widget>[
          if (showSpinner)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Icon(icon, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label),
          ),
        ],
      ),
    );
  }
}
