// BlablaX — Guest link sheet.
//
// Creates a read-only guest link (`POST /conversations/:id/guest-link
// {expiresInDays: 7}`) and shows it with copy / share / revoke.
// The link opens the returned `url` verbatim — it carries the /api/v1
// prefix (`https://blablax-we.onrender.com/api/v1/guest/<token>`), so
// the app never rebuilds the URL. Revoke calls
// `DELETE /memory/guest-links/:id` with the server-returned `id`.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import '../../data/models/memory_models.dart';
import '../../data/repositories/memory_repository.dart';

class GuestLinkSheet {
  GuestLinkSheet._();

  /// Shows the guest-link sheet for [conversationId]. Creates the link
  /// on open; copy/share/revoke all hit the real endpoints.
  static Future<void> show(
    BuildContext context, {
    required String conversationId,
    required MemoryRepository repository,
  }) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    GuestLink? link;
    String? error;
    try {
      link = await repository.createGuestLink(
        conversationId: conversationId,
        expiresInDays: 7,
      );
    } on AppException catch (e) {
      error = e.message;
    }
    if (!context.mounted) return;
    if (link == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.guestLinkFailed(error ?? ''))),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) {
        return _GuestLinkSheetBody(link: link!, repository: repository);
      },
    );
  }
}

class _GuestLinkSheetBody extends StatefulWidget {
  const _GuestLinkSheetBody({required this.link, required this.repository});

  final GuestLink link;
  final MemoryRepository repository;

  @override
  State<_GuestLinkSheetBody> createState() => _GuestLinkSheetBodyState();
}

class _GuestLinkSheetBodyState extends State<_GuestLinkSheetBody> {
  bool _revoked = false;
  bool _revoking = false;

  Future<void> _revoke() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() => _revoking = true);
    try {
      await widget.repository.revokeGuestLink(widget.link.revokeId);
      if (!mounted) return;
      setState(() => _revoked = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.linkRevoked)),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _revoking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(BlablaXSpace.screenPadding),
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              l10n.guestLinkTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: BlablaXSpace.sm),
            Text(l10n.guestLinkBody),
            const SizedBox(height: BlablaXSpace.sm),
            Text(
              l10n.guestLinkExpires,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: BlablaXSpace.md),
            if (_revoked)
              Text(
                l10n.linkRevoked,
                key: const Key('guestLinkRevoked'),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              )
            else ...<Widget>[
              SelectableText(
                widget.link.url,
                key: const Key('guestLinkUrl'),
                style: const TextStyle(
                  color: BlablaXColors.blue,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: BlablaXSpace.md),
              Wrap(
                spacing: BlablaXSpace.sm,
                runSpacing: BlablaXSpace.sm,
                children: <Widget>[
                  FilledButton.icon(
                    key: const Key('copyGuestLinkButton'),
                    icon: const Icon(Icons.copy),
                    label: Text(l10n.copyLink),
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: widget.link.url),
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(l10n.linkCopied)),
                      );
                    },
                  ),
                  OutlinedButton.icon(
                    key: const Key('shareGuestLinkButton'),
                    icon: const Icon(Icons.share_outlined),
                    label: Text(l10n.shareGuestLink),
                    onPressed: () =>
                        Share.share(widget.link.url),
                  ),
                  TextButton.icon(
                    key: const Key('revokeGuestLinkButton'),
                    icon: const Icon(Icons.link_off_outlined),
                    label: Text(l10n.revokeLink),
                    onPressed: _revoking ? null : _revoke,
                  ),
                ],
              ),
            ],
            const SizedBox(height: BlablaXSpace.sm),
          ],
        ),
      ),
      ),
    );
  }
}
