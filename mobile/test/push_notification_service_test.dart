import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/notifications/push_notification_service.dart';

void main() {
  test('register-device payload matches the backend RegisterDeviceDto',
      () {
    final payload = buildRegisterDevicePayload(
      deviceId: 'device-123',
      pushToken: 'fcm-token-abc',
    );
    expect(payload, <String, String>{
      'device_id': 'device-123',
      'platform': 'android',
      'push_token': 'fcm-token-abc',
      'provider': 'fcm',
    });
  });
}
