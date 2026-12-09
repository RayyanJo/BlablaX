// BlablaX — Ask your conversation (`/memory/ask/:id`).
//
// Asks a question about an imported WhatsApp export
// (`POST /memory/ask {importId, question}`) or a live conversation
// (`POST /memory/ask {conversationId, question}`). The answer comes
// with citations; every citation is tappable and shows the message
// snippet, the sender and the date.
//
// Live conversations need memory opt-in first — the contract has no
// GET for the current opt-in state, so the screen shows the opt-in
// explanation + enable button (`POST /conversations/:id/memory-opt-in`)
// until the user enables it, with a clear "AI can read this
// conversation" tag once enabled. Imports need no opt-in.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/core/utils/text_direction.dart';
import 'package:blablax/core/utils/time_format.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import '../../data/models/memory_models.dart';
import '../../data/repositories/memory_repository.dart';
import '../providers/memory_providers.dart';

/// Which source the ask screen answers about.
enum MemoryAskSource { import, conversation }

class MemoryAskScreen extends ConsumerStatefulWidget {
  const MemoryAskScreen({
    super.key,
    required this.sourceId,
    required this.source,
    this.title,
    this.repository,
  });

  final String sourceId;
  final MemoryAskSource source;
  final String? title;

  /// Injected repository (tests). Defaults to the live provider.
  final MemoryRepository? repository;

  @override
  ConsumerState<MemoryAskScreen> createState() => _MemoryAskScreenState();
}

class _MemoryAskScreenState extends ConsumerState<MemoryAskScreen> {
  final TextEditingController _questionController = TextEditingController();
  bool _asking = false;
  bool _optedIn = false;
  bool _enablingOptIn = false;
  MemoryAskAnswer? _answer;
  String? _error;

  bool get _isLive => widget.source == MemoryAskSource.conversation;

  MemoryRepository get _repo =>
      widget.repository ?? ref.read(memoryRepositoryProvider);

  @override
  void dispose() {
    _questionController.dispose();
    super.dispose();
  }

  Future<void> _enableOptIn() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() => _enablingOptIn = true);
    try {
      final bool enabled = await _repo.setMemoryOptIn(
        conversationId: widget.sourceId,
        enabled: true,
      );
      if (!mounted) return;
      setState(() => _optedIn = enabled);
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.optInFailed(e.message))),
      );
    } finally {
      if (mounted) setState(() => _enablingOptIn = false);
    }
  }

  Future<void> _ask() async {
    final String question = _questionController.text.trim();
    if (question.isEmpty || _asking) return;
    if (_isLive && !_optedIn) return;
    setState(() {
      _asking = true;
      _error = null;
    });
    try {
      final MemoryAskAnswer answer = await _repo.ask(
        importId: _isLive ? null : widget.sourceId,
        conversationId: _isLive ? widget.sourceId : null,
        question: question,
      );
      if (!mounted) return;
      setState(() => _answer = answer);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  void _showCitation(MemoryCitation citation) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String date = citation.createdAt == null
        ? ''
        : '${citation.createdAt!.toLocal().day}/${citation.createdAt!.toLocal().month}/${citation.createdAt!.toLocal().year} '
            '${formatTimeOfDay(citation.createdAt!)}';
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(
          citation.senderName == null || citation.senderName!.isEmpty
              ? l10n.citations
              : citation.senderName!,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Directionality(
              textDirection: detectTextDirection(citation.snippet) ??
                  Directionality.of(context),
              child: Text(citation.snippet),
            ),
            if (date.isNotEmpty) ...<Widget>[
              const SizedBox(height: BlablaXSpace.sm),
              Text(
                date,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool canAsk =
        !_asking && (!_isLive || _optedIn);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title ?? l10n.askConversation),
        actions: <Widget>[
          if (_isLive)
            IconButton(
              icon: const Icon(Icons.checklist_outlined),
              tooltip: l10n.openDecisions,
              onPressed: () =>
                  context.push('/memory/decisions/${widget.sourceId}'),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(BlablaXSpace.screenPadding),
        children: <Widget>[
          if (_isLive && !_optedIn)
            Card(
              key: const Key('optInCard'),
              color: BlablaXColors.blue.withOpacity(0.08),
              child: Padding(
                padding: const EdgeInsets.all(BlablaXSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l10n.optInTitle,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: BlablaXSpace.sm),
                    Text(l10n.optInBody),
                    const SizedBox(height: BlablaXSpace.md),
                    FilledButton(
                      key: const Key('enableOptInButton'),
                      onPressed:
                          _enablingOptIn ? null : _enableOptIn,
                      child: _enablingOptIn
                          ? Text(l10n.asking)
                          : Text(l10n.optInEnable),
                    ),
                  ],
                ),
              ),
            )
          else if (_isLive)
            Chip(
              key: const Key('optInOnChip'),
              avatar: const Icon(
                Icons.visibility_outlined,
                size: 16,
                color: BlablaXColors.blue,
              ),
              label: Text(l10n.optInOn),
            ),
          const SizedBox(height: BlablaXSpace.md),
          Text(l10n.askHint),
          const SizedBox(height: BlablaXSpace.md),
          TextField(
            key: const Key('askQuestionField'),
            controller: _questionController,
            decoration: InputDecoration(
              labelText: l10n.askQuestionLabel,
              suffixIcon: IconButton(
                key: const Key('askButton'),
                icon: const Icon(Icons.send),
                tooltip: l10n.askButton,
                onPressed: canAsk ? _ask : null,
              ),
            ),
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _ask(),
            enabled: canAsk,
          ),
          if (_asking)
            const Padding(
              padding: EdgeInsets.only(top: BlablaXSpace.md),
              child: LinearProgressIndicator(),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: BlablaXSpace.md),
              child: Text(
                _error!,
                key: const Key('askError'),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          if (_answer != null) ...<Widget>[
            const SizedBox(height: BlablaXSpace.md),
            Card(
              key: const Key('askAnswer'),
              child: Padding(
                padding: const EdgeInsets.all(BlablaXSpace.md),
                child: Directionality(
                  textDirection:
                      detectTextDirection(_answer!.answer) ??
                          Directionality.of(context),
                  child: Text(_answer!.answer),
                ),
              ),
            ),
            if (_answer!.citations.isNotEmpty) ...<Widget>[
              const SizedBox(height: BlablaXSpace.md),
              Text(
                l10n.citations,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: BlablaXSpace.sm),
              ..._answer!.citations.map(
                (MemoryCitation citation) => ListTile(
                  key: Key('citation-${citation.messageId}'),
                  leading: const Icon(
                    Icons.format_quote,
                    color: BlablaXColors.blue,
                  ),
                  title: Text(
                    citation.snippet,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    l10n.citationFrom(
                      citation.senderName ?? '',
                      citation.createdAt == null
                          ? ''
                          : '${citation.createdAt!.toLocal().day}/${citation.createdAt!.toLocal().month}/${citation.createdAt!.toLocal().year}',
                    ),
                  ),
                  onTap: () => _showCitation(citation),
                ),
              ),
            ],
          ] else if (!_asking && _error == null)
            Padding(
              padding: const EdgeInsets.only(top: BlablaXSpace.xl),
              child: Text(
                l10n.askEmpty,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
