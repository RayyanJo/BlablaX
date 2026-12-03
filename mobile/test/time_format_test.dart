import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/utils/time_format.dart';
import 'package:blablax/features/chat/data/models/message.dart';

void main() {
  group('formatTimeOfDay', () {
    test('a UTC timestamp renders in local time, not server time', () {
      // The reported bug: group createdAt 2026-12-03T08:27:52Z rendered
      // as "08:27" while the phone's local time was 11:27 (+03).
      final DateTime utc = DateTime.utc(2026, 12, 3, 8, 27, 52);
      final DateTime local = utc.toLocal();
      expect(
        formatTimeOfDay(utc),
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}',
      );
    });

    test('UTC 08:27 renders as 11:27 in Asia/Amman (+03)', () {
      // Only meaningful where the device zone is +03; skip elsewhere so
      // the suite stays green in CI (UTC). Run with TZ=Asia/Amman to
      // exercise it: TZ=Asia/Amman flutter test test/time_format_test.dart
      if (DateTime.utc(2026, 1, 1).toLocal().timeZoneOffset !=
          const Duration(hours: 3)) {
        markTestSkipped(
          'local timezone is not +03; run with TZ=Asia/Amman',
        );
        return;
      }
      expect(
        formatTimeOfDay(DateTime.utc(2026, 12, 3, 8, 27, 52)),
        '11:27',
      );
    });

    test('a parsed server timestamp formats in local time end to end', () {
      final Message message = Message.fromJson(<String, dynamic>{
        'id': 'm1',
        'conversationId': 'c1',
        'senderId': 'u1',
        'type': 'text',
        'content': 'hello',
        'createdAt': '2026-12-03T08:27:52.000Z',
      });
      final DateTime local = message.createdAt.toLocal();
      expect(
        formatTimeOfDay(message.createdAt),
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}',
      );
    });

    test('pads single-digit hours and minutes', () {
      expect(formatTimeOfDay(DateTime(2026, 12, 3, 9, 5)), '09:05');
      expect(formatTimeOfDay(DateTime(2026, 12, 3, 0, 0)), '00:00');
    });
  });
}
