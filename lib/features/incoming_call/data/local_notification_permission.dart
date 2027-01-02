import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/incoming_notification_status.dart';

abstract interface class LocalNotificationPermission {
  Future<IncomingNotificationPermission> read();
  Future<IncomingNotificationPermission> request(String requestId);
  Future<void> cancel(String requestId);
}

/// The fixed methods return only the OS permission category. Only an opaque ephemeral request correlation ID;
/// no registration tokens or arbitrary parameters. The iOS host is limited to the demo app bundle.
final class PlatformLocalNotificationPermission
    implements LocalNotificationPermission {
  static const channel = MethodChannel(
    'tech.restoreinternet.familiar/local_notification_permission_v1',
  );
  const PlatformLocalNotificationPermission();
  Future<IncomingNotificationPermission> _invoke(
    String method, [
    String? id,
  ]) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
      return IncomingNotificationPermission.unavailable;
    }
    try {
      return switch (await channel.invokeMethod<String>(method, id)) {
        'notDetermined' => IncomingNotificationPermission.notDetermined,
        'denied' => IncomingNotificationPermission.denied,
        'authorized' => IncomingNotificationPermission.authorized,
        'limited' => IncomingNotificationPermission.limited,
        _ => IncomingNotificationPermission.unavailable,
      };
    } catch (_) {
      return IncomingNotificationPermission.unavailable;
    }
  }

  @override
  Future<IncomingNotificationPermission> read() => _invoke('read');
  @override
  Future<IncomingNotificationPermission> request(String requestId) =>
      _invoke('request', requestId);
  @override
  Future<void> cancel(String requestId) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      await channel.invokeMethod<void>('cancel', requestId);
    } catch (_) {
      /* no permission reversal or retry */
    }
  }
}
