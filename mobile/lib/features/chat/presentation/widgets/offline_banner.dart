import 'package:flutter/material.dart';

/// Banner shown at the top of a chat while the device is offline.
/// TODO: localise this string (l10n key `offlineBanner`) once the l10n
/// setup owned by the core agent is available; the English literal below
/// is the fallback, not the final copy.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({required this.isOffline, super.key});

  final bool isOffline;

  @override
  Widget build(BuildContext context) {
    if (!isOffline) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Theme.of(context).colorScheme.errorContainer,
      child: Row(
        children: <Widget>[
          Icon(
            Icons.wifi_off_outlined,
            size: 18,
            color: Theme.of(context).colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              // TODO: replace with the localised `offlineBanner` string.
              'You are offline — messages will send when you reconnect.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
