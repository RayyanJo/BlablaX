// QrScanHandler tests: resolving a scanned code without a camera.
// A non-BlablaX code and an unknown user are honest, non-crashing
// outcomes; only a valid code for a real user resolves to a profile.
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/contacts/data/models/public_profile.dart';
import 'package:blablax/features/contacts/data/repositories/contacts_repository.dart';
import 'package:blablax/features/qr/presentation/qr_scan_handler.dart';

class _FakeContactsRepository implements ContactsRepository {
  final Map<String, PublicProfile> users = <String, PublicProfile>{
    'd270e9d5-2dd9-4211-a55a-8a83fe1b0627': const PublicProfile(
      id: 'd270e9d5-2dd9-4211-a55a-8a83fe1b0627',
      displayName: 'Ibrahim',
      bio: 'Hello',
    ),
  };

  @override
  Future<PublicProfile> getPublicProfile(String userId) async {
    final PublicProfile? profile = users[userId];
    if (profile == null) {
      throw const ContactNotFoundException(
        'User not found.',
        code: 'user_not_found',
      );
    }
    return profile;
  }

  @override
  Future<Conversation> createDm(String userId) =>
      throw UnimplementedError();
}

void main() {
  const String knownId = 'd270e9d5-2dd9-4211-a55a-8a83fe1b0627';
  const String unknownId = '11111111-2222-3333-4444-555555555555';

  late QrScanHandler handler;

  setUp(() {
    handler = QrScanHandler(_FakeContactsRepository());
  });

  test('valid BlablaX code for a real user resolves to their profile',
      () async {
    final QrScanResult result =
        await handler.resolve('blablax://v1/user/$knownId');
    expect(result, isA<QrScanFound>());
    expect((result as QrScanFound).profile.displayName, 'Ibrahim');
  });

  test('non-BlablaX code stays scannable (not a crash, not a result)',
      () async {
    for (final String raw in <String>[
      'https://example.com',
      'blablax://v2/user/$knownId',
      'blablax://v1/user/not-a-uuid',
      'hello',
      '',
    ]) {
      expect(await handler.resolve(raw), isA<QrScanNotBlablaX>());
    }
    expect(await handler.resolve(null), isA<QrScanNotBlablaX>());
  });

  test('valid code for an unknown user is "user not found"', () async {
    expect(
      await handler.resolve('blablax://v1/user/$unknownId'),
      isA<QrScanUserNotFound>(),
    );
  });

  test('resolveUserId accepts a bare id', () async {
    final QrScanResult result = await handler.resolveUserId(knownId);
    expect(result, isA<QrScanFound>());
    expect(
      await handler.resolveUserId(unknownId),
      isA<QrScanUserNotFound>(),
    );
  });

  test('a network failure is rethrown, not disguised as "not BlablaX"',
      () async {
    final QrScanHandler failing = QrScanHandler(_ThrowingRepository());
    expect(
      () => failing.resolve('blablax://v1/user/$knownId'),
      throwsA(isA<AppException>()),
    );
  });
}

class _ThrowingRepository implements ContactsRepository {
  @override
  Future<PublicProfile> getPublicProfile(String userId) async {
    throw const AppException('Could not reach the server.');
  }

  @override
  Future<Conversation> createDm(String userId) =>
      throw UnimplementedError();
}
