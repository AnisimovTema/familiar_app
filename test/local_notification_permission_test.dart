import 'dart:async';

import 'package:familiar/features/incoming_call/data/local_notification_permission.dart';
import 'package:familiar/features/incoming_call/domain/incoming_notification_status.dart';
import 'package:familiar/features/incoming_call/presentation/local_notification_permission_cubit.dart';
import 'package:familiar/features/incoming_call/presentation/incoming_notification_status_panel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class FakePermission implements LocalNotificationPermission {
  int reads = 0, requests = 0;
  final requestIds = <String>[];
  final cancelledIds = <String>[];
  @override
  Future<void> cancel(String id) async {
    cancelledIds.add(id);
  }

  IncomingNotificationPermission value =
      IncomingNotificationPermission.notDetermined;
  Completer<IncomingNotificationPermission>? pending;
  @override
  Future<IncomingNotificationPermission> read() async {
    reads++;
    return value;
  }

  @override
  Future<IncomingNotificationPermission> request(String id) async {
    requests++;
    requestIds.add(id);
    return pending == null ? value : await pending!.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('read only on resume; request only explicit undetermined and single flight; stale callback refreshed', () async {
    final fake = FakePermission();
    final c = LocalNotificationPermissionCubit(fake);
    c.resume();
    await Future<void>.delayed(Duration.zero);
    expect(fake.reads, 1);
    expect(fake.requests, 0);
    expect(c.state.canRequest, true);
    fake.pending = Completer();
    final first = c.requestExplicitly();
    await c.requestExplicitly();
    expect(fake.requests, 1);
    c.suspend();
    expect(fake.cancelledIds, fake.requestIds);
    c.resume();
    fake.value = IncomingNotificationPermission.denied;
    fake.pending!.complete(IncomingNotificationPermission.authorized);
    await first;
    expect(c.state.permission, IncomingNotificationPermission.denied);
    expect(fake.reads, 2);
    await c.requestExplicitly();
    expect(fake.requests, 1);
    await c.close();
  });
  test('closed while pending does not publish late result', () async {
    final fake = FakePermission();
    final c = LocalNotificationPermissionCubit(fake);
    c.resume();
    await Future<void>.delayed(Duration.zero);
    fake.pending = Completer();
    final f = c.requestExplicitly();
    await c.close();
    expect(fake.cancelledIds, fake.requestIds);
    fake.pending!.complete(IncomingNotificationPermission.authorized);
    await f;
    expect(c.isClosed, true);
  });
  test('typed channel unknown/malformed/unsupported fail closed, read cannot request', () async {
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(
        PlatformLocalNotificationPermission.channel,
        null,
      );
    });
    dynamic result = 'authorized';
    messenger.setMockMethodCallHandler(
      PlatformLocalNotificationPermission.channel,
      (MethodCall call) async {
        calls.add(call.method);
        expect(call.arguments, call.method == 'read' ? null : 'a' * 32);
        return result;
      },
    );
    const port = PlatformLocalNotificationPermission();
    expect(await port.read(), IncomingNotificationPermission.authorized);
    expect(calls, ['read']);
    result = 'unknown';
    expect(await port.read(), IncomingNotificationPermission.unavailable);
    result = true;
    expect(await port.read(), IncomingNotificationPermission.unavailable);
    result = 'limited';
    expect(
      await port.request('a' * 32),
      IncomingNotificationPermission.limited,
    );
    await port.cancel('a' * 32);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(await port.read(), IncomingNotificationPermission.unavailable);
    expect(calls, ['read', 'read', 'read', 'request', 'cancel']);
  });
  testWidgets(
    'explicit local permission button independent of demo toggle and media',
    (tester) async {
      final fake = FakePermission();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                IncomingNotificationDemoSettings(permissionPort: fake),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(fake.requests, 0);
      final button = find.byKey(const Key('incomingPermissionRequest'));
      await tester.ensureVisible(button);
      fake.value = IncomingNotificationPermission.authorized;
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(fake.requests, 1);
      expect(find.text('Allowed'), findsOneWidget);
      expect(find.text('Not configured'), findsOneWidget);
      expect(find.text('Not connected'), findsOneWidget);
      expect(button, findsNothing);
    },
  );
  testWidgets(
    'popping route cancels exact outstanding request before route disposal',
    (tester) async {
      final fake = FakePermission();
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: nav, home: const Scaffold()),
      );
      nav.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: ListView(
              children: [
                IncomingNotificationDemoSettings(permissionPort: fake),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.byKey(const Key('incomingPermissionRequest'));
      await tester.ensureVisible(button);
      fake.pending = Completer();
      await tester.tap(button);
      await tester.pump();
      expect(fake.requestIds.length, 1);
      expect(fake.cancelledIds, isEmpty);
      nav.currentState!.pop();
      await tester.pump();
      expect(fake.cancelledIds, fake.requestIds);
      fake.pending!.complete(IncomingNotificationPermission.authorized);
      await tester.pumpAndSettle();
      expect(find.byType(IncomingNotificationDemoSettings), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
