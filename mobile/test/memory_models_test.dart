import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/memory/data/models/memory_models.dart';

void main() {
  test('MemoryImportResult parses the contract shape', () {
    final result = MemoryImportResult.fromJson(<String, dynamic>{
      'importId': 'imp-1',
      'messageCount': 120,
      'participants': <String>['Ahmad', 'Sara'],
    });
    expect(result.importId, 'imp-1');
    expect(result.messageCount, 120);
    expect(result.participants, <String>['Ahmad', 'Sara']);
  });

  test('MemoryImport parses the list shape', () {
    final item = MemoryImport.fromJson(<String, dynamic>{
      'id': 'imp-1',
      'title': 'Family',
      'messageCount': 120,
      'createdAt': '2026-12-09T08:00:00Z',
    });
    expect(item.title, 'Family');
    expect(item.messageCount, 120);
    expect(item.createdAt, isNotNull);
  });

  test('MemoryAskAnswer parses answer + citations', () {
    final answer = MemoryAskAnswer.fromJson(<String, dynamic>{
      'answer': 'Friday.',
      'citations': <Map<String, dynamic>>[
        <String, dynamic>{
          'messageId': 'm1',
          'snippet': 'Meet Friday.',
          'senderName': 'Ahmad',
          'createdAt': '2026-12-05T17:00:00Z',
        },
      ],
    });
    expect(answer.answer, 'Friday.');
    expect(answer.citations, hasLength(1));
    expect(answer.citations.first.senderName, 'Ahmad');
    expect(answer.citations.first.snippet, 'Meet Friday.');
  });

  test('MemoryDecision parses decision and appointment shapes', () {
    final decision = MemoryDecision.fromJson(<String, dynamic>{
      'id': 'd1',
      'text': 'Ship on Monday',
      'kind': 'decision',
      'createdBy': 'u1',
      'createdAt': '2026-12-09T08:00:00Z',
    });
    expect(decision.isAppointment, isFalse);
    final appointment = MemoryDecision.fromJson(<String, dynamic>{
      'id': 'd2',
      'text': 'Call the bank',
      'kind': 'appointment',
      'dueAt': '2026-12-12T10:00:00Z',
      'messageId': 'm9',
      'createdBy': 'u1',
      'createdAt': '2026-12-09T08:00:00Z',
    });
    expect(appointment.isAppointment, isTrue);
    expect(appointment.dueAt, isNotNull);
    expect(appointment.messageId, 'm9');
  });

  test('GuestLink parses the contract shape and revokes by id', () {
    final link = GuestLink.fromJson(<String, dynamic>{
      'id': 'gl-1',
      'token': 'tok-1',
      'url': 'https://blablax-we.onrender.com/api/v1/guest/tok-1',
      'expiresAt': '2026-12-16T00:00:00Z',
    });
    // The url is used verbatim — it carries the /api/v1 prefix.
    expect(link.url, 'https://blablax-we.onrender.com/api/v1/guest/tok-1');
    expect(link.expiresAt, isNotNull);
    // Revoke uses the server-returned id, not the token.
    expect(link.revokeId, 'gl-1');
    final withoutId = GuestLink.fromJson(<String, dynamic>{
      'token': 'tok-1',
      'url': 'https://blablax-we.onrender.com/api/v1/guest/tok-1',
    });
    expect(withoutId.revokeId, 'tok-1');
  });
}
