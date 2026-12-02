// BlablaX — Agent Council watch screen.
//
// The user (moderator) watches the agents debate live, posts into the
// room, pauses/resumes/stops the debate, reorders or skips agenda
// items, and approves/rejects proposals.
//
// Must NOT fake anything: the room is loaded from GET /ai/councils/:id
// (polled while running); when the backend is unreachable or no
// provider key is configured, the UI shows an error state — never a
// canned debate. Uses the existing ApiClient (JWT from secure storage)
// and plain Material widgets only; it does not touch theme files.

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/network/api_client.dart';

class CouncilScreen extends StatefulWidget {
  const CouncilScreen({required this.councilId, super.key});

  final String councilId;

  @override
  State<CouncilScreen> createState() => _CouncilScreenState();
}

class _CouncilScreenState extends State<CouncilScreen> {
  final _api = ApiClient();
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  Map<String, dynamic>? _room;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_room?['status'] == 'running' && mounted) _refresh(silent: true);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final res = await _api.get<Map<String, dynamic>>('/ai/councils/${widget.councilId}');
      if (!mounted) return;
      setState(() {
        _room = res.data;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _act(String path, {Object? data}) async {
    setState(() => _busy = true);
    try {
      await _api.post<void>(path, data: data);
      await _refresh(silent: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Action failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Map<String, dynamic>> get _agenda {
    final raw = _room?['agenda'] as List<dynamic>? ?? [];
    return raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  List<Map<String, dynamic>> get _messages {
    final raw = _room?['messages'] as List<dynamic>? ?? [];
    return raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  List<Map<String, dynamic>> get _proposals {
    final raw = _room?['proposals'] as List<dynamic>? ?? [];
    return raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> _moveAgendaItem(int index, int delta) async {
    final ids = _agenda.map((a) => a['id'] as String).toList();
    final next = index + delta;
    if (next < 0 || next >= ids.length) return;
    final moved = ids.removeAt(index);
    ids.insert(next, moved);
    await _act('/ai/councils/${widget.councilId}/agenda/reorder', data: {'orderedIds': ids});
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    return Scaffold(
      appBar: AppBar(
        title: Text(room?['topic'] as String? ?? 'Agent Council'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () => _refresh(),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && room == null
              ? _ErrorState(message: _error!, onRetry: () => _refresh())
              : Column(
                  children: [
                    _StatusBar(room: room!),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: () => _refresh(silent: true),
                        child: ListView(
                          controller: _scrollController,
                          padding: const EdgeInsets.all(16),
                          children: [
                            const _SectionTitle('Agenda — tap ↑ ↓ to prioritise'),
                            ..._agenda.asMap().entries.map((entry) {
                              final i = entry.key;
                              final item = entry.value;
                              return _AgendaTile(
                                item: item,
                                busy: _busy,
                                onMoveUp: i > 0 ? () => _moveAgendaItem(i, -1) : null,
                                onMoveDown: i < _agenda.length - 1 ? () => _moveAgendaItem(i, 1) : null,
                                onSkip: item['status'] == 'pending'
                                    ? () => _act('/ai/councils/${widget.councilId}/agenda/${item['id']}/skip')
                                    : null,
                              );
                            }),
                            const SizedBox(height: 16),
                            const _SectionTitle('Live debate'),
                            if (_messages.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 16),
                                child: Text(
                                  'No messages yet. Start the debate and watch the agents talk.',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ..._messages.map((m) => _CouncilMessageTile(message: m)),
                            const SizedBox(height: 16),
                            const _SectionTitle('Proposals — never applied automatically'),
                            if (_proposals.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 16),
                                child: Text(
                                  'No proposals yet. Each agenda item produces one after its debate.',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ..._proposals.map((p) => _ProposalCard(
                                  proposal: p,
                                  busy: _busy,
                                  onApprove: p['status'] == 'pending'
                                      ? () => _act(
                                            '/ai/councils/${widget.councilId}/proposals/${p['id']}/approve',
                                            data: {'approvalId': p['approvalId']},
                                          )
                                      : null,
                                  onReject: p['status'] == 'pending'
                                      ? () => _act(
                                            '/ai/councils/${widget.councilId}/proposals/${p['id']}/reject',
                                          )
                                      : null,
                                )),
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 16),
                                child: Text(
                                  'Could not refresh: $_error',
                                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    _ModeratorBar(
                      controller: _messageController,
                      status: room['status'] as String? ?? '',
                      busy: _busy,
                      onSend: () {
                        final text = _messageController.text;
                        if (text.trim().isEmpty) return;
                        _messageController.clear();
                        _act('/ai/councils/${widget.councilId}/message', data: {'content': text});
                      },
                      onStart: () => _act('/ai/councils/${widget.councilId}/start'),
                      onPause: () => _act('/ai/councils/${widget.councilId}/pause'),
                      onResume: () => _act('/ai/councils/${widget.councilId}/resume'),
                      onStop: () => _act('/ai/councils/${widget.councilId}/stop'),
                    ),
                  ],
                ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.room});

  final Map<String, dynamic> room;

  @override
  Widget build(BuildContext context) {
    final status = room['status'] as String? ?? '';
    final participants = (room['participants'] as List<dynamic>? ?? [])
        .map((p) => (p as Map)['displayName'] as String? ?? '')
        .where((s) => s.isNotEmpty)
        .join(' · ');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Status: $status', style: Theme.of(context).textTheme.titleSmall),
          if (participants.isNotEmpty) Text(participants, style: Theme.of(context).textTheme.bodySmall),
          if (room['lastError'] != null)
            Text(
              'Stopped with error: ${room['lastError']}',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const Text(
            'Council rooms are not end-to-end encrypted — agents must read the messages to debate them.',
            style: TextStyle(fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}

class _AgendaTile extends StatelessWidget {
  const _AgendaTile({
    required this.item,
    required this.busy,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onSkip,
  });

  final Map<String, dynamic> item;
  final bool busy;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(child: Text('${(item['order'] as int? ?? 0) + 1}')),
        title: Text(item['title'] as String? ?? ''),
        subtitle: Text('${item['status']} · ${item['target']}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_upward),
              tooltip: 'Move up (prioritise)',
              onPressed: busy ? null : onMoveUp,
            ),
            IconButton(
              icon: const Icon(Icons.arrow_downward),
              tooltip: 'Move down',
              onPressed: busy ? null : onMoveDown,
            ),
            if (onSkip != null)
              TextButton(onPressed: busy ? null : onSkip, child: const Text('Skip')),
          ],
        ),
      ),
    );
  }
}

class _CouncilMessageTile extends StatelessWidget {
  const _CouncilMessageTile({required this.message});

  final Map<String, dynamic> message;

  @override
  Widget build(BuildContext context) {
    final isUser = message['senderType'] == 'user';
    final turn = message['turn'];
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
      decoration: BoxDecoration(
        color: isUser
            ? Theme.of(context).colorScheme.primaryContainer
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isUser
                ? 'Moderator (you)'
                : '${message['displayName'] ?? 'Agent'} · ${message['model'] ?? ''}${turn is int && turn > 0 ? ' · turn $turn' : ''}',
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: 4),
          Text(message['content'] as String? ?? ''),
        ],
      ),
    );
  }
}

class _ProposalCard extends StatelessWidget {
  const _ProposalCard({
    required this.proposal,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  final Map<String, dynamic> proposal;
  final bool busy;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(proposal['title'] as String? ?? '', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            Text('Target: ${proposal['target'] ?? ''}', style: Theme.of(context).textTheme.bodySmall),
            Text(proposal['change'] as String? ?? ''),
            const SizedBox(height: 4),
            Text('Risks: ${proposal['risks'] ?? ''}', style: Theme.of(context).textTheme.bodySmall),
            Text('Status: ${proposal['status']}', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            Row(
              children: [
                FilledButton(
                  onPressed: busy ? null : onApprove,
                  child: const Text('Approve'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: busy ? null : onReject,
                  child: const Text('Reject'),
                ),
              ],
            ),
            const Text(
              'Approving only marks the proposal approved. Nothing is applied automatically — a human applies the patch.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeratorBar extends StatelessWidget {
  const _ModeratorBar({
    required this.controller,
    required this.status,
    required this.busy,
    required this.onSend,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onStop,
  });

  final TextEditingController controller;
  final String status;
  final bool busy;
  final VoidCallback onSend;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final canControl = status != 'stopped' && status != 'completed';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    decoration: const InputDecoration(
                      hintText: 'Message the council as moderator…',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    minLines: 1,
                    maxLines: 3,
                    onSubmitted: (_) => onSend(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(icon: const Icon(Icons.send), tooltip: 'Send', onPressed: busy ? null : onSend),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                FilledButton(onPressed: busy || !canControl ? null : onStart, child: const Text('Start')),
                OutlinedButton(onPressed: busy || status != 'running' ? null : onPause, child: const Text('Pause')),
                OutlinedButton(onPressed: busy || status != 'paused' ? null : onResume, child: const Text('Resume')),
                OutlinedButton(onPressed: busy || !canControl ? null : onStop, child: const Text('Stop')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
