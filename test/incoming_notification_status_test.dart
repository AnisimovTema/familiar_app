import 'package:familiar/features/incoming_call/domain/incoming_notification_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('default means unconfigured and unobserved, not denied or off', () {
    const status = IncomingNotificationStatus();
    expect(status.preference, IncomingNotificationPreference.notConfigured);
    expect(status.permission, IncomingNotificationPermission.notChecked);
    expect(status.provider, IncomingNotificationProvider.notConfigured);
    expect(status.incomingCallsAvailable, isFalse);
  });
  test('all 72 combinations remain unavailable in dormant prototype', () {
    var count = 0;
    for (final preference in IncomingNotificationPreference.values) {
      for (final permission in IncomingNotificationPermission.values) {
        for (final provider in IncomingNotificationProvider.values) {
          final status = IncomingNotificationStatus(
            preference: preference,
            permission: permission,
            provider: provider,
          );
          expect(status.preference, preference);
          expect(status.permission, permission);
          expect(status.provider, provider);
          expect(status.incomingCallsAvailable, isFalse);
          count++;
        }
      }
    }
    expect(count, 72);
  });
}
