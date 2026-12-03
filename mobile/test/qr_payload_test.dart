// QR payload format tests: `blablax://v1/user/<uuid>` — strict parsing,
// never throws, never accepts anything else.
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/qr/qr_payload.dart';

void main() {
  const String uuid = 'd270e9d5-2dd9-4211-a55a-8a83fe1b0627';
  const String otherUuid = 'BCFE3918-37E7-4A7B-92B0-AEB2C1A2CE2F';

  group('QrPayload.encode', () {
    test('produces blablax://v1/user/<uuid>', () {
      expect(QrPayload.encode(uuid), 'blablax://v1/user/$uuid');
    });
  });

  group('QrPayload.tryParse', () {
    test('accepts a valid payload', () {
      expect(QrPayload.tryParse('blablax://v1/user/$uuid'), uuid);
    });

    test('accepts an uppercase UUID', () {
      expect(
        QrPayload.tryParse('blablax://v1/user/$otherUuid'),
        otherUuid,
      );
    });

    test('round-trips encode', () {
      expect(QrPayload.tryParse(QrPayload.encode(uuid)), uuid);
    });

    test('rejects a wrong scheme', () {
      expect(QrPayload.tryParse('https://v1/user/$uuid'), isNull);
      expect(QrPayload.tryParse('blablax2://v1/user/$uuid'), isNull);
    });

    test('rejects a wrong version', () {
      expect(QrPayload.tryParse('blablax://v2/user/$uuid'), isNull);
      expect(QrPayload.tryParse('blablax://v1.0/user/$uuid'), isNull);
    });

    test('rejects a non-UUID id', () {
      expect(QrPayload.tryParse('blablax://v1/user/not-a-uuid'), isNull);
      expect(QrPayload.tryParse('blablax://v1/user/123'), isNull);
    });

    test('rejects a wrong path', () {
      expect(QrPayload.tryParse('blablax://v1/group/$uuid'), isNull);
      expect(QrPayload.tryParse('blablax://v1/user/'), isNull);
      expect(
        QrPayload.tryParse('blablax://v1/user/$uuid/extra'),
        isNull,
      );
    });

    test('rejects a random URL', () {
      expect(
        QrPayload.tryParse('https://example.com/some/page'),
        isNull,
      );
    });

    test('rejects query strings and fragments', () {
      expect(QrPayload.tryParse('blablax://v1/user/$uuid?x=1'), isNull);
      expect(QrPayload.tryParse('blablax://v1/user/$uuid#top'), isNull);
    });

    test('rejects empty, blank and null input', () {
      expect(QrPayload.tryParse(''), isNull);
      expect(QrPayload.tryParse('   '), isNull);
      expect(QrPayload.tryParse(null), isNull);
    });

    test('never throws on garbage', () {
      for (final String garbage in <String>[
        '://',
        'blablax://',
        '%%%%',
        'blablax://v1/user/%20',
        '\nblablax://v1/user/$uuid\n',
      ]) {
        expect(() => QrPayload.tryParse(garbage), returnsNormally);
      }
      // A payload padded with whitespace is still valid (trimmed).
      expect(
        QrPayload.tryParse('\nblablax://v1/user/$uuid\n'),
        uuid,
      );
    });
  });

  group('QrPayload.tryParseUserIdOrId', () {
    test('accepts a full payload', () {
      expect(
        QrPayload.tryParseUserIdOrId('blablax://v1/user/$uuid'),
        uuid,
      );
    });

    test('accepts a bare UUID', () {
      expect(QrPayload.tryParseUserIdOrId(uuid), uuid);
    });

    test('rejects anything else', () {
      expect(QrPayload.tryParseUserIdOrId('not-an-id'), isNull);
      expect(QrPayload.tryParseUserIdOrId(''), isNull);
    });
  });
}
