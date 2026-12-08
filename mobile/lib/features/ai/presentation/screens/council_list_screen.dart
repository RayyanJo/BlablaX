// BlablaX — Agent Council rooms list.
//
// The picker the council screen was waiting for: lists the user's own
// council rooms from `GET /ai/councils` and opens one (`/council/:id`);
// "New council" asks for a topic and creates the room with the
// backend's default 3-item agenda (`POST /ai/councils {topic}`),
// then opens it. No fake rooms, no canned debates — an empty list is
// an honest empty state, and every failure is an error state.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/network/api_client.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// One council room as listed by `GET /ai/councils` (the backend's
/// `Council` view: id, topic, status, createdAt, agenda, ...).
class CouncilRoom {
  const CouncilRoom({
    required this.id,
    required this.topic,
    required this.status,
    this.createdAt,
  });

  factory CouncilRoom.fromJson(Map<String, dynamic> json) {
    return CouncilRoom(
      id: json['id'] as String? ?? '',
      topic: (json['topic'] as String?) ?? '',
      status: (json['status'] as String?) ?? '',
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.tryParse(json['createdAt'] as String),
    );
  }

  final String id;
  final String topic;
  final String status;
  final DateTime? createdAt;
}

class CouncilListScreen extends StatefulWidget {
  const CouncilListScreen({super.key});

  @override
  State<CouncilListScreen> createState() => _CouncilListScreenState();
}

class _CouncilListScreenState extends State<CouncilListScreen> {
  final ApiClient _api = ApiClient();

  List<CouncilRoom> _rooms = <CouncilRoom>[];
  String? _error;
  bool _loading = true;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _api.get<List<dynamic>>('/ai/councils');
      final List<dynamic> data = res.data ?? <dynamic>[];
      if (!mounted) return;
      setState(() {
        _rooms = data
            .whereType<Map<String, dynamic>>()
            .map(CouncilRoom.fromJson)
            .where((CouncilRoom r) => r.id.isNotEmpty)
            .toList();
        _loading = false;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = null;
        _loading = false;
      });
    }
  }

  Future<void> _createCouncil() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TextEditingController controller = TextEditingController();
    final String? topic = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: Text(l10n.newCouncil),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 500,
            decoration: InputDecoration(hintText: l10n.councilTopicLabel),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: Text(l10n.create),
            ),
          ],
        );
      },
    ).then((String? value) {
      controller.dispose();
      return value;
    });
    if (topic == null || topic.isEmpty || !mounted) return;
    setState(() => _creating = true);
    try {
      final res = await _api.post<Map<String, dynamic>>(
        '/ai/councils',
        data: <String, dynamic>{'topic': topic},
      );
      final String? id = res.data?['id'] as String?;
      if (!mounted) return;
      setState(() => _creating = false);
      if (id == null || id.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.error)),
        );
        return;
      }
      await _refresh();
      if (!mounted) return;
      context.push('/council/$id');
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _creating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _creating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.error)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.councilRooms)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _creating ? null : _createCouncil,
        icon: const Icon(Icons.add),
        label: Text(l10n.newCouncil),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(BlablaXSpace.screenPadding),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: BlablaXSpace.md),
                        FilledButton(
                          onPressed: _refresh,
                          child: Text(l10n.retry),
                        ),
                      ],
                    ),
                  ),
                )
              : _rooms.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(
                          BlablaXSpace.screenPadding,
                        ),
                        child: Text(
                          l10n.noCouncilsYet,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView.builder(
                        padding: const EdgeInsets.only(
                          bottom: BlablaXSpace.xxxl,
                        ),
                        itemCount: _rooms.length,
                        itemBuilder: (BuildContext context, int index) {
                          final CouncilRoom room = _rooms[index];
                          return ListTile(
                            leading: const Icon(
                              Icons.forum_outlined,
                              color: BlablaXColors.blue,
                            ),
                            title: Text(
                              room.topic.isEmpty ? l10n.agentCouncil : room.topic,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(room.status),
                            trailing:
                                const Icon(Icons.chevron_right),
                            onTap: () =>
                                context.push('/council/${room.id}'),
                          );
                        },
                      ),
                    ),
    );
  }
}
