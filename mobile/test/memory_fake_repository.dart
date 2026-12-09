// Shared fake for the memory widget tests: same response shapes as
// the API contract, no network, no platform channels.

import 'dart:typed_data';

import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/features/memory/data/models/memory_models.dart';
import 'package:blablax/features/memory/data/repositories/memory_repository.dart';

class FakeMemoryRepository implements MemoryRepository {
  FakeMemoryRepository({
    this.imports = const <MemoryImport>[],
    this.importResult,
    this.importError,
    this.askAnswer,
    this.askError,
    this.optInResult = true,
    this.decisions = const <MemoryDecision>[],
    this.guestLink,
    this.guestLinkError,
  });

  List<MemoryImport> imports;
  MemoryImportResult? importResult;
  AppException? importError;
  MemoryAskAnswer? askAnswer;
  AppException? askError;
  bool optInResult;
  List<MemoryDecision> decisions;
  GuestLink? guestLink;
  AppException? guestLinkError;

  int importCalls = 0;
  int listImportsCalls = 0;
  int deleteImportCalls = 0;
  int askCalls = 0;
  int optInCalls = 0;
  int listDecisionsCalls = 0;
  int extractDecisionsCalls = 0;
  int createDecisionCalls = 0;
  int updateDecisionCalls = 0;
  int deleteDecisionCalls = 0;
  int createGuestLinkCalls = 0;
  int revokeGuestLinkCalls = 0;

  String? lastAskQuestion;
  String? lastAskImportId;
  String? lastAskConversationId;
  String? lastRevokedId;
  bool? lastOptInEnabled;

  @override
  Future<MemoryImportResult> importWhatsApp({
    required MemoryImportFile file,
    required bool confirmRights,
  }) async {
    importCalls++;
    if (importError != null) throw importError!;
    return importResult ??
        const MemoryImportResult(
          importId: 'imp-1',
          messageCount: 42,
          participants: <String>['Ahmad', 'Sara'],
        );
  }

  @override
  Future<List<MemoryImport>> listImports() async {
    listImportsCalls++;
    return List<MemoryImport>.of(imports);
  }

  @override
  Future<void> deleteImport(String importId) async {
    deleteImportCalls++;
    imports = imports.where((i) => i.id != importId).toList();
  }

  @override
  Future<MemoryAskAnswer> ask({
    String? importId,
    String? conversationId,
    required String question,
  }) async {
    askCalls++;
    lastAskQuestion = question;
    lastAskImportId = importId;
    lastAskConversationId = conversationId;
    if (askError != null) throw askError!;
    return askAnswer ??
        MemoryAskAnswer(
          answer: 'They agreed to meet on Friday.',
          citations: <MemoryCitation>[
            MemoryCitation(
              messageId: 'm1',
              snippet: 'Let us meet on Friday at 5.',
              senderName: 'Ahmad',
              createdAt: DateTime(2026, 12, 5, 17, 0),
            ),
          ],
        );
  }

  @override
  Future<bool> setMemoryOptIn({
    required String conversationId,
    required bool enabled,
  }) async {
    optInCalls++;
    lastOptInEnabled = enabled;
    return optInResult;
  }

  @override
  Future<List<MemoryDecision>> listDecisions(String conversationId) async {
    listDecisionsCalls++;
    return List<MemoryDecision>.of(decisions);
  }

  @override
  Future<List<MemoryDecision>> extractDecisions(
    String conversationId,
  ) async {
    extractDecisionsCalls++;
    return List<MemoryDecision>.of(decisions);
  }

  @override
  Future<MemoryDecision> createDecision({
    required String conversationId,
    required String text,
    required String kind,
    DateTime? dueAt,
  }) async {
    createDecisionCalls++;
    final decision = MemoryDecision(
      id: 'd-${decisions.length + 1}',
      text: text,
      kind: kind,
      dueAt: dueAt,
      createdAt: DateTime(2026, 12, 9),
    );
    decisions = <MemoryDecision>[...decisions, decision];
    return decision;
  }

  @override
  Future<MemoryDecision> updateDecision({
    required String decisionId,
    required String text,
    required String kind,
    DateTime? dueAt,
  }) async {
    updateDecisionCalls++;
    final updated = MemoryDecision(
      id: decisionId,
      text: text,
      kind: kind,
      dueAt: dueAt,
      createdAt: DateTime(2026, 12, 9),
    );
    decisions = decisions
        .map((d) => d.id == decisionId ? updated : d)
        .toList();
    return updated;
  }

  @override
  Future<void> deleteDecision(String decisionId) async {
    deleteDecisionCalls++;
    decisions = decisions.where((d) => d.id != decisionId).toList();
  }

  @override
  Future<GuestLink> createGuestLink({
    required String conversationId,
    int? expiresInDays,
  }) async {
    createGuestLinkCalls++;
    if (guestLinkError != null) throw guestLinkError!;
    return guestLink ??
        GuestLink(
          id: 'gl-1',
          token: 'tok-1',
          url: 'https://blablax-we.onrender.com/api/v1/guest/tok-1',
          expiresAt: DateTime(2026, 12, 16),
        );
  }

  @override
  Future<void> revokeGuestLink(String linkId) async {
    revokeGuestLinkCalls++;
    lastRevokedId = linkId;
  }
}

MemoryImportFile fakeTxtFile() => MemoryImportFile(
      name: 'chat.txt',
      bytes: Uint8List.fromList('Ahmad: hello\nSara: hi'.codeUnits),
    );
