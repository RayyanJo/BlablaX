import 'package:flutter/material.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/contacts/data/models/public_profile.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';

/// Profile sheet shown after a QR scan (or an ID lookup) resolves to
/// a real user: avatar placeholder circle with the initial, display
/// name and bio. "Start chat" is the only action — it calls
/// [onStartChat], and the caller navigates to the DM it returns.
/// The sheet never shows an email or a phone number: the public
/// profile does not carry them.
class ScannedUserSheet extends StatefulWidget {
  const ScannedUserSheet({
    required this.profile,
    required this.onStartChat,
    super.key,
  });

  final PublicProfile profile;

  /// Creates (or returns) the DM with this user and returns its
  /// conversation id.
  final Future<String> Function() onStartChat;

  /// Opens the sheet and returns the created DM's conversation id, or
  /// null when dismissed without starting a chat.
  static Future<String?> show(
    BuildContext context, {
    required PublicProfile profile,
    required Future<String> Function() onStartChat,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext sheetContext) => ScannedUserSheet(
        profile: profile,
        onStartChat: onStartChat,
      ),
    );
  }

  @override
  State<ScannedUserSheet> createState() => _ScannedUserSheetState();
}

class _ScannedUserSheetState extends State<ScannedUserSheet> {
  bool _starting = false;
  String? _error;

  Future<void> _startChat() async {
    if (_starting) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final String conversationId = await widget.onStartChat();
      if (!mounted) return;
      Navigator.of(context).pop(conversationId);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = e.toString().replaceFirst('AppException(null): ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final PublicProfile profile = widget.profile;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          BlablaXSpace.screenPadding,
          BlablaXSpace.md,
          BlablaXSpace.screenPadding,
          BlablaXSpace.xxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            PremiumAvatar(
              label: profile.displayName,
              imageUrl: profile.avatarUrl,
              radius: 36,
              showRing: true,
            ),
            const SizedBox(height: BlablaXSpace.md),
            Text(
              profile.displayName.isEmpty ? 'BlablaX' : profile.displayName,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
              textAlign: TextAlign.center,
            ),
            if (profile.bio != null && profile.bio!.isNotEmpty) ...<Widget>[
              const SizedBox(height: BlablaXSpace.sm),
              Text(
                profile.bio!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: BlablaXSpace.md),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: BlablaXSpace.xxl),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('scannedUserStartChatButton'),
                onPressed: _starting ? null : _startChat,
                child: _starting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.startChat),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
