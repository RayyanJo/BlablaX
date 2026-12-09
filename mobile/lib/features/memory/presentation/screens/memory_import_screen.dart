// BlablaX — WhatsApp import screen (`/memory/import`).
//
// Picks a WhatsApp `.txt` export, uploads it with
// `POST /memory/imports` (multipart `file` + confirmRights=true) and
// shows the server's preview (message count + participants). The
// rights checkbox is mandatory: the upload button stays disabled
// without it. The import list below comes from `GET /memory/imports`;
// each row deletes (`DELETE /memory/imports/:id`) or opens Ask
// (`/memory/ask/:id?source=import`). A corrupt export surfaces the
// server's honest error — never a fake success.

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/core/utils/time_format.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import '../../data/models/memory_models.dart';
import '../../data/repositories/memory_repository.dart';
import '../providers/memory_providers.dart';

/// Picks one `.txt` file. Injectable so widget tests can fake the
/// platform file picker without platform channels.
typedef MemoryFilePicker = Future<MemoryImportFile?> Function();

Future<MemoryImportFile?> _defaultPickTxtFile() async {
  final FilePickerResult? result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: <String>['txt'],
    withData: true,
  );
  final PlatformFile? picked = result?.files.firstOrNull;
  final Uint8List? bytes = picked?.bytes;
  if (picked == null || bytes == null) return null;
  return MemoryImportFile(name: picked.name, bytes: bytes);
}

class MemoryImportScreen extends ConsumerStatefulWidget {
  const MemoryImportScreen({
    super.key,
    this.repository,
    this.pickFile = _defaultPickTxtFile,
  });

  /// Injected repository (tests). Defaults to the live provider.
  final MemoryRepository? repository;

  /// Injected file picker (tests). Defaults to FilePicker (.txt only).
  final MemoryFilePicker pickFile;

  @override
  ConsumerState<MemoryImportScreen> createState() => _MemoryImportScreenState();
}

class _MemoryImportScreenState extends ConsumerState<MemoryImportScreen> {
  MemoryImportFile? _file;
  bool _confirmRights = false;
  bool _uploading = false;
  MemoryImportResult? _result;
  String? _error;
  List<MemoryImport>? _imports;
  String? _listError;
  bool _deletingId = false;

  MemoryRepository get _repo =>
      widget.repository ?? ref.read(memoryRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _loadImports();
  }

  Future<void> _loadImports() async {
    try {
      final List<MemoryImport> imports = await _repo.listImports();
      if (!mounted) return;
      setState(() {
        _imports = imports;
        _listError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _listError = _messageOf(e));
    }
  }

  static String _messageOf(Object e) =>
      e is AppException ? e.message : e.toString();

  Future<void> _pickFile() async {
    final MemoryImportFile? picked = await widget.pickFile();
    if (picked == null || !mounted) return;
    setState(() {
      _file = picked;
      _result = null;
      _error = null;
    });
  }

  Future<void> _upload() async {
    final MemoryImportFile? file = _file;
    if (file == null || !_confirmRights || _uploading) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() {
      _uploading = true;
      _error = null;
      _result = null;
    });
    try {
      final MemoryImportResult result = await _repo.importWhatsApp(
        file: file,
        confirmRights: true,
      );
      if (!mounted) return;
      setState(() => _result = result);
      await _loadImports();
    } on AppException catch (e) {
      if (!mounted) return;
      // A corrupt / unparseable export: the server says so, and the
      // screen repeats its message instead of inventing a success.
      setState(() => _error = l10n.importFailed(e.message));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _deleteImport(MemoryImport import) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(l10n.deleteImport),
        content: Text(l10n.deleteImportConfirm),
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
    setState(() => _deletingId = true);
    try {
      await _repo.deleteImport(import.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.importDeleted)),
      );
      await _loadImports();
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _deletingId = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool canUpload =
        _file != null && _confirmRights && !_uploading;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.importWhatsApp)),
      body: ListView(
        padding: const EdgeInsets.all(BlablaXSpace.screenPadding),
        children: <Widget>[
          Text(
            l10n.importWhatsAppHint,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: BlablaXSpace.lg),
          OutlinedButton.icon(
            key: const Key('pickTxtFileButton'),
            icon: const Icon(Icons.attach_file),
            label: Text(l10n.pickTxtFile),
            onPressed: _uploading ? null : _pickFile,
          ),
          const SizedBox(height: BlablaXSpace.sm),
          Text(
            _file == null
                ? l10n.noFileChosen
                : _file!.name,
            key: const Key('chosenFileName'),
          ),
          const SizedBox(height: BlablaXSpace.lg),
          CheckboxListTile(
            key: const Key('confirmRightsCheckbox'),
            value: _confirmRights,
            onChanged: _uploading
                ? null
                : (bool? value) =>
                    setState(() => _confirmRights = value ?? false),
            title: Text(l10n.confirmRights),
            subtitle: Text(l10n.confirmRightsHint),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
          ),
          const SizedBox(height: BlablaXSpace.sm),
          FilledButton(
            key: const Key('uploadImportButton'),
            onPressed: canUpload ? _upload : null,
            child: _uploading
                ? Text(l10n.importUploading)
                : Text(l10n.uploadImport),
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: BlablaXSpace.md),
            Text(
              _error!,
              key: const Key('importError'),
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
          if (_result != null) ...<Widget>[
            const SizedBox(height: BlablaXSpace.md),
            Card(
              key: const Key('importResult'),
              color: BlablaXColors.blue.withOpacity(0.08),
              child: Padding(
                padding: const EdgeInsets.all(BlablaXSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l10n.importResult(_result!.messageCount),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (_result!.participants.isNotEmpty)
                      Text(
                        l10n.importParticipants(
                          _result!.participants.join(', '),
                        ),
                      ),
                    const SizedBox(height: BlablaXSpace.sm),
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.question_answer_outlined),
                      label: Text(l10n.askConversation),
                      onPressed: () => context.push(
                        '/memory/ask/${_result!.importId}?source=import',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: BlablaXSpace.xl),
          Text(
            l10n.importsTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: BlablaXSpace.sm),
          if (_listError != null)
            Text(
              _listError!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
              ),
            )
          else if (_imports == null)
            const Center(child: CircularProgressIndicator())
          else if (_imports!.isEmpty)
            Text(l10n.importsEmpty)
          else
            ..._imports!.map(
              (MemoryImport import) => ListTile(
                key: Key('import-${import.id}'),
                leading: const Icon(
                  Icons.file_upload_outlined,
                  color: BlablaXColors.blue,
                ),
                title: Text(
                  import.title.isEmpty ? import.id : import.title,
                ),
                subtitle: Text(
                  '${import.messageCount} · '
                  '${import.createdAt == null ? '' : formatTimeOfDay(import.createdAt!)}',
                ),
                trailing: IconButton(
                  key: Key('delete-import-${import.id}'),
                  icon: const Icon(Icons.delete_outline),
                  tooltip: l10n.deleteImport,
                  onPressed: _deletingId ? null : () => _deleteImport(import),
                ),
                onTap: () => context.push(
                  '/memory/ask/${import.id}?source=import',
                ),
              ),
            ),
        ],
      ),
    );
  }
}
