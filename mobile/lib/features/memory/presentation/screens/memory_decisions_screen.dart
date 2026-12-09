// BlablaX — Decisions & appointments board
// (`/memory/decisions/:conversationId`).
//
// Lists `GET /conversations/:id/decisions`, adds via
// `POST /conversations/:id/decisions`, edits via
// `PATCH /memory/decisions/:id`, deletes via
// `DELETE /memory/decisions/:id`. "Extract automatically" calls
// `POST /conversations/:id/decisions/extract` — the server extracts
// decisions on demand (daily cap, requires opt-in) and returns the
// extracted list, which replaces the board; `GET decisions` only
// displays the stored board and is never used as the extraction call.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import '../../data/models/memory_models.dart';
import '../../data/repositories/memory_repository.dart';
import '../providers/memory_providers.dart';

class MemoryDecisionsScreen extends ConsumerStatefulWidget {
  const MemoryDecisionsScreen({
    super.key,
    required this.conversationId,
    this.repository,
  });

  final String conversationId;

  /// Injected repository (tests). Defaults to the live provider.
  final MemoryRepository? repository;

  @override
  ConsumerState<MemoryDecisionsScreen> createState() =>
      _MemoryDecisionsScreenState();
}

class _MemoryDecisionsScreenState extends ConsumerState<MemoryDecisionsScreen> {
  List<MemoryDecision>? _decisions;
  String? _error;
  bool _extracting = false;

  /// The dialog's text controller. It is NOT disposed when the dialog
  /// closes: the pop animation still rebuilds the TextField, and
  /// disposing it then crashes ("used after being disposed"). It is
  /// replaced (old one disposed) when the next dialog opens, and
  /// disposed for good when this screen is disposed.
  TextEditingController? _dialogController;

  MemoryRepository get _repo =>
      widget.repository ?? ref.read(memoryRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final List<MemoryDecision> decisions =
          await _repo.listDecisions(widget.conversationId);
      if (!mounted) return;
      setState(() {
        _decisions = decisions;
        _error = null;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    }
  }

  /// "Extract automatically": `POST .../decisions/extract`, then the
  /// board is replaced with the extracted list. Extraction shares the
  /// daily cap and requires memory opt-in — a failure (cap hit,
  /// opt-in off) surfaces the server's message, never a fake list.
  Future<void> _extract() async {
    setState(() => _extracting = true);
    try {
      final List<MemoryDecision> extracted =
          await _repo.extractDecisions(widget.conversationId);
      if (!mounted) return;
      setState(() {
        _decisions = extracted;
        _error = null;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  void dispose() {
    _dialogController?.dispose();
    super.dispose();
  }

  Future<void> _editDecision({MemoryDecision? existing}) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    _dialogController?.dispose();
    final TextEditingController textController =
        TextEditingController(text: existing?.text ?? '');
    _dialogController = textController;
    String kind = existing?.kind ?? 'decision';
    DateTime? dueAt = existing?.dueAt;
    final bool? saved = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            return AlertDialog(
              title: Text(
                existing == null ? l10n.addDecision : l10n.editDecision,
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextField(
                    key: const Key('decisionTextField'),
                    controller: textController,
                    decoration: InputDecoration(
                      labelText: l10n.decisionTextLabel,
                    ),
                    autofocus: true,
                  ),
                  const SizedBox(height: BlablaXSpace.md),
                  SegmentedButton<String>(
                    segments: <ButtonSegment<String>>[
                      ButtonSegment<String>(
                        value: 'decision',
                        label: Text(l10n.decisionKindDecision),
                      ),
                      ButtonSegment<String>(
                        value: 'appointment',
                        label: Text(l10n.decisionKindAppointment),
                      ),
                    ],
                    selected: <String>{kind},
                    onSelectionChanged: (Set<String> value) =>
                        setDialogState(() => kind = value.first),
                  ),
                  if (kind == 'appointment') ...<Widget>[
                    const SizedBox(height: BlablaXSpace.md),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            dueAt == null
                                ? l10n.dueDate
                                : '${dueAt!.toLocal().day}/${dueAt!.toLocal().month}/${dueAt!.toLocal().year}',
                          ),
                        ),
                        TextButton(
                          key: const Key('pickDueDateButton'),
                          onPressed: () async {
                            final DateTime? picked = await showDatePicker(
                              context: context,
                              initialDate: dueAt ?? DateTime.now(),
                              firstDate: DateTime.now(),
                              lastDate: DateTime.now()
                                  .add(const Duration(days: 365 * 2)),
                            );
                            if (picked != null) {
                              setDialogState(() => dueAt = picked);
                            }
                          },
                          child: Text(l10n.pickDate),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () {
                    FocusManager.instance.primaryFocus?.unfocus();
                    Navigator.of(dialogContext).pop(false);
                  },
                  child: Text(l10n.cancel),
                ),
                FilledButton(
                  key: const Key('saveDecisionButton'),
                  onPressed: () {
                    FocusManager.instance.primaryFocus?.unfocus();
                    Navigator.of(dialogContext).pop(true);
                  },
                  child: Text(l10n.save),
                ),
              ],
            );
          },
        );
      },
    );
    final String text = textController.text.trim();
    if (saved != true || text.isEmpty || !mounted) return;
    try {
      if (existing == null) {
        await _repo.createDecision(
          conversationId: widget.conversationId,
          text: text,
          kind: kind,
          dueAt: kind == 'appointment' ? dueAt : null,
        );
      } else {
        await _repo.updateDecision(
          decisionId: existing.id,
          text: text,
          kind: kind,
          dueAt: kind == 'appointment' ? dueAt : null,
        );
      }
      _snack(l10n.decisionSaved);
      await _load();
    } on AppException catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _deleteDecision(MemoryDecision decision) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(l10n.decisionDeleteConfirm),
        content: Text(decision.text),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _repo.deleteDecision(decision.id);
      _snack(l10n.decisionDeleted);
      await _load();
    } on AppException catch (e) {
      _snack(e.message);
    }
  }

  String _dueLabel(MemoryDecision decision) {
    if (decision.dueAt == null) return '';
    final DateTime d = decision.dueAt!.toLocal();
    return '${d.day}/${d.month}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.decisionsTitle),
        actions: <Widget>[
          IconButton(
            key: const Key('extractDecisionsButton'),
            icon: const Icon(Icons.auto_awesome_outlined),
            tooltip: l10n.extractDecisions,
            onPressed: _extracting ? null : _extract,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const Key('addDecisionButton'),
        onPressed: () => _editDecision(),
        tooltip: l10n.addDecision,
        child: const Icon(Icons.add),
      ),
      body: _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: BlablaXSpace.md),
                  FilledButton(
                    onPressed: () => _load(),
                    child: Text(l10n.retry),
                  ),
                ],
              ),
            )
          : _decisions == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: () => _load(),
                  child: _decisions!.isEmpty
                      ? ListView(
                          children: <Widget>[
                            const SizedBox(height: 64),
                            Text(
                              l10n.decisionsEmpty,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        )
                      : ListView.builder(
                          itemCount: _decisions!.length,
                          itemBuilder: (BuildContext context, int index) {
                            final MemoryDecision decision = _decisions![index];
                            return ListTile(
                              key: Key('decision-${decision.id}'),
                              leading: Icon(
                                decision.isAppointment
                                    ? Icons.event_outlined
                                    : Icons.check_circle_outlined,
                                color: BlablaXColors.blue,
                              ),
                              title: Text(decision.text),
                              subtitle: Text(
                                decision.isAppointment
                                    ? '${l10n.decisionKindAppointment}'
                                        '${_dueLabel(decision).isEmpty ? '' : ' · ${_dueLabel(decision)}'}'
                                    : l10n.decisionKindDecision,
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined),
                                    tooltip: l10n.editDecision,
                                    onPressed: () =>
                                        _editDecision(existing: decision),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    tooltip: l10n.delete,
                                    onPressed: () =>
                                        _deleteDecision(decision),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}
