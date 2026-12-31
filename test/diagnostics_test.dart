import 'dart:convert';
import 'dart:io';

import 'package:familiar/features/diagnostics/domain/diagnostic_allowlists.dart';

import 'package:familiar/features/auth/presentation/auth_bloc.dart';
import 'package:familiar/features/chat/presentation/chat_bloc.dart';
import 'package:familiar/features/diagnostics/domain/diagnostics.dart';
import 'package:familiar/features/diagnostics/presentation/diagnostic_screen.dart';
import 'package:familiar/app/build_entry.dart';
import 'package:familiar/app/build_config.dart';
import 'package:familiar/features/diagnostics/data/diagnostic_observers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class PrivateObject {
  @override
  String toString() => throw StateError('must never serialize');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('only static allowed frames; no raw path, symbol, query, secret', () {
    final log = Diagnostics();
    log.record(
      DiagnosticEvent.flutterError,
      stack: StackTrace.fromString(
        '#0 SECRET_METHOD (package:familiar/features/chat/presentation/chat_bloc.dart:57:4)\n'
        '#1 SECRET (file:///home/name/private.dart:1:2)\n'
        '#2 SECRET (package:familiar/secret/password.dart:1:2)\n'
        '#3 SECRET (package:familiar/features/chat/presentation/chat_bloc.dart:45:9?token=SECRET)',
      ),
    );
    final json = log.snapshot();
    expect(json, contains('features/chat/presentation/chat_bloc.dart:57'));
    for (final secret in ['SECRET', '/home/name', 'password.dart', 'token=']) {
      expect(json, isNot(contains(secret)));
    }
  });
  test('frame coordinates must fit frozen source; column never exported', () {
    const file = 'features/chat/presentation/chat_bloc.dart';
    final bounds = safeFileBounds[file]!;
    final report = Diagnostics.frames(
      StackTrace.fromString(
        [
          '#0 payload (package:familiar/$file:987654:32109)',
          '#1 payload (package:familiar/$file:57:32109)',
          '#2 payload (package:familiar/$file:0:1)',
          '#3 payload (package:familiar/$file:57:0)',
          '#4 payload (package:familiar/$file:${bounds.$1 + 1}:1)',
          '#5 payload (package:familiar/$file:57:${bounds.$2 + 1})',
          '#6 payload (package:familiar/$file:57:4)',
          '#7 payload (package:familiar/$file:${bounds.$1}:1)',
        ].join('\n'),
      ),
    );
    expect(report, ['$file:57', '$file:${bounds.$1}']);
    expect(report.join(), isNot(contains('987654')));
    expect(report.join(), isNot(contains('32109')));
    expect(report.join(), isNot(contains(':57:4')));
  });
  test('all approved frame bounds match exact source files', () {
    for (final entry in safeFileBounds.entries) {
      final lines = File('lib/${entry.key}').readAsLinesSync();
      final maxCol =
          lines.fold<int>(
            0,
            (max, line) => line.length > max ? line.length : max,
          ) +
          1;
      expect(entry.value, (lines.length, maxCol), reason: entry.key);
    }
  });
  test('closed enum data, untrusted object string never called', () {
    final log = Diagnostics();
    log.record(
      DiagnosticEvent.blocEvent,
      bloc: PrivateObject(),
      action: PrivateObject(),
    );
    expect(log.snapshot(), contains('unknown'));
    expect(log.snapshot(), isNot(contains('PrivateObject')));
  });
  test('event content and correlation stripped to type and local seq', () {
    final log = Diagnostics();
    final action = ChatSubmitted('TOKEN_SECRET email@example.org');
    log.record(DiagnosticEvent.blocEvent, action: action);
    log.record(DiagnosticEvent.blocTransition, action: action);
    final entries = (jsonDecode(log.snapshot())['entries'] as List);
    expect(entries[0]['correlation'], entries[1]['correlation']);
    expect(entries[0]['action'], 'ChatSubmitted');
    expect(log.snapshot(), isNot(contains('TOKEN_SECRET')));
    log.clear();
    log.record(DiagnosticEvent.blocTransition, action: action);
    expect(log.snapshot(), isNot(contains('correlation')));
  });
  test('bounded frames, entries, bytes, release same redaction', () {
    final log = Diagnostics(capacity: 10);
    final frame =
        '#0 x (package:familiar/features/chat/presentation/chat_bloc.dart:57:4)';
    final stack = StackTrace.fromString(List.filled(2000, frame).join('\n'));
    for (var i = 0; i < 180; i++) {
      log.record(DiagnosticEvent.blocError, stack: stack);
    }
    final report = jsonDecode(log.snapshot());
    final entries = report['entries'] as List;
    expect(entries.length, 10);
    expect(entries.last['frames'], hasLength(12));
    expect(
      utf8.encode(log.snapshot()).length,
      lessThanOrEqualTo(Diagnostics.maxBytes),
    );
    expect(
      report['mode'],
      kReleaseMode
          ? 'release'
          : kProfileMode
          ? 'profile'
          : 'debug',
    );
    expect(entries.last['severity'], 'error');
    expect(entries.last['seq'], 180);
  });
  test('production-sized ring retains bounded UTF-8 bytes', () {
    final log = Diagnostics();
    final stack = StackTrace.fromString(
      List.filled(
        12,
        '#0 x (package:familiar/features/chat/presentation/chat_bloc.dart:57:4)',
      ).join('\n'),
    );
    for (var i = 0; i < 200; i++) {
      log.record(DiagnosticEvent.blocError, stack: stack);
    }
    expect(
      utf8.encode(log.snapshot()).length,
      lessThanOrEqualTo(Diagnostics.maxBytes),
    );
    expect((jsonDecode(log.snapshot())['entries'] as List).last['seq'], 200);
  });
  testWidgets('review frozen payload then native share; clear never shares', (
    tester,
  ) async {
    final log = Diagnostics();
    log.record(DiagnosticEvent.startup);
    final reviewed = log.snapshot();
    final calls = <MethodCall>[];
    const channel = MethodChannel(
      'tech.restoreinternet.familiar/diagnostic_share_v1',
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call);
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(MaterialApp(home: DiagnosticScreen(log: log)));
    expect(find.byKey(const Key('diagnosticsPreview')), findsOneWidget);
    expect(calls, isEmpty);
    log.record(DiagnosticEvent.routePush);
    await tester.tap(find.byKey(const Key('diagnosticsShare')));
    await tester.pumpAndSettle();
    expect(calls.length, 1);
    expect(calls.single.method, 'share');
    expect(utf8.decode(calls.single.arguments as List<int>), reviewed);
    await tester.tap(find.byKey(const Key('diagnosticsClear')));
    await tester.pumpAndSettle();
    expect(calls.length, 1);
    expect(jsonDecode(log.snapshot())['entries'], isEmpty);
  });
  testWidgets(
    'actual build entry blocked prod offers local diagnostics; no automatic share',
    (tester) async {
      final old = FlutterError.onError;
      final oldPlatform = PlatformDispatcher.instance.onError;
      final oldBloc = Bloc.observer;
      addTearDown(() {
        FlutterError.onError = old;
        PlatformDispatcher.instance.onError = oldPlatform;
        Bloc.observer = oldBloc;
        Diagnostics.active = null;
      });
      installDiagnostics(Diagnostics());
      await tester.pumpWidget(
        buildFamiliarEntry(FamiliarBuildConfig.parse(declaredFlavor: 'prod')),
      );
      await tester.pumpAndSettle();
      expect(Diagnostics.active!.snapshot(), contains('startup'));
      expect(find.text('Diagnostics'), findsOneWidget);
      await tester.tap(find.text('Diagnostics'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('diagnosticsShare')), findsOneWidget);
      expect(Diagnostics.active!.snapshot(), contains('routePush'));
    },
  );
  testWidgets(
    'actual demo build entry, BLoC and tab action log, diagnostics profile',
    (tester) async {
      final old = FlutterError.onError;
      final oldPlatform = PlatformDispatcher.instance.onError;
      final oldBloc = Bloc.observer;
      addTearDown(() {
        FlutterError.onError = old;
        PlatformDispatcher.instance.onError = oldPlatform;
        Bloc.observer = oldBloc;
        Diagnostics.active = null;
      });
      final log = Diagnostics();
      installDiagnostics(log);
      await tester.pumpWidget(buildFamiliarEntry(FamiliarBuildConfig.parse()));
      await tester.pumpAndSettle();
      for (final key in ['authDemoEntry', 'authSkipDemoPin']) {
        final target = find.byKey(Key(key));
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const Key('nav:profile')));
      await tester.pumpAndSettle();
      final tile = find.byKey(const Key('profileDiagnostics'));
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('diagnosticsPreview')), findsOneWidget);
      expect(log.snapshot(), contains('AuthDemoRequested'));
      expect(log.snapshot(), contains('tabProfile'));
      expect(log.snapshot(), contains('routePush'));
    },
  );
  testWidgets(
    'framework and root-isolate hooks record sanitized stack and preserve handling',
    (tester) async {
      final old = FlutterError.onError;
      final oldPlatform = PlatformDispatcher.instance.onError;
      final oldBloc = Bloc.observer;
      addTearDown(() {
        FlutterError.onError = old;
        PlatformDispatcher.instance.onError = oldPlatform;
        Bloc.observer = oldBloc;
        Diagnostics.active = null;
      });
      var frameworkCalled = 0, platformCalled = 0;
      FlutterError.onError = (_) => frameworkCalled++;
      PlatformDispatcher.instance.onError = (_, _) {
        platformCalled++;
        return false;
      };
      final log = Diagnostics();
      installDiagnostics(log);
      final stack = StackTrace.fromString(
        '#0 secret (package:familiar/features/chat/presentation/chat_bloc.dart:24:8)',
      );
      FlutterError.onError!(
        FlutterErrorDetails(
          exception: StateError('private exception payload'),
          stack: stack,
        ),
      );
      final handled = PlatformDispatcher.instance.onError!(
        StateError('private async payload'),
        stack,
      );
      expect(frameworkCalled, 1);
      expect(platformCalled, 1);
      expect(handled, isFalse);
      final report = log.snapshot();
      expect(report, contains('flutterError'));
      expect(report, contains('uncaughtError'));
      expect(report, contains('chat_bloc.dart:24'));
      expect(report, isNot(contains('private')));
      expect(report, isNot(contains('secret')));
    },
  );
  test('auth action type has no credential data', () {
    final log = Diagnostics();
    log.record(DiagnosticEvent.blocEvent, action: const AuthStarted());
    expect(log.snapshot(), contains('AuthStarted'));
  });
}
