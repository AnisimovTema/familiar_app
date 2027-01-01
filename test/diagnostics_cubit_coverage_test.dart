import 'dart:convert';

import 'package:familiar/app/build_config.dart';
import 'package:familiar/app/build_entry.dart';
import 'package:familiar/features/diagnostics/data/diagnostic_observers.dart';
import 'package:familiar/features/diagnostics/domain/diagnostic_session_binding.dart';
import 'package:familiar/features/diagnostics/domain/diagnostics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _SecretState {
  @override
  String toString() => throw StateError('PRIVATE_STATE_SERIALIZATION');
}

class _ProbeCubit extends Cubit<Object> {
  _ProbeCubit() : super(Object());
  void change() => emit(_SecretState());
}

class _ProbeBloc extends Bloc<Object, Object> {
  _ProbeBloc() : super(Object()) {
    on<Object>((_, emit) => emit(_SecretState()));
  }
}

List<Map<String, dynamic>> rows(Diagnostics log) =>
    (jsonDecode(log.snapshot())['entries'] as List)
        .cast<Map<String, dynamic>>();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void preserveHooks() {
    final flutter = FlutterError.onError;
    final platform = PlatformDispatcher.instance.onError;
    final observer = Bloc.observer;
    addTearDown(() {
      FlutterError.onError = flutter;
      PlatformDispatcher.instance.onError = platform;
      Bloc.observer = observer;
      Diagnostics.active = null;
    });
  }

  test(
    'Cubit has one state-free breadcrumb, Bloc transition not duplicated',
    () async {
      preserveHooks();
      final log = Diagnostics();
      installDiagnostics(log);
      final cubit = _ProbeCubit();
      cubit.change();
      final bloc = _ProbeBloc();
      bloc.add(_SecretState());
      await Future<void>.delayed(Duration.zero);
      await cubit.close();
      await bloc.close();
      expect(rows(log).map((r) => r['event']), [
        'startup',
        'blocTransition',
        'blocEvent',
        'blocTransition',
      ]);
      final change = rows(log)[1];
      expect(change['bloc'], 'unknown');
      expect(
        change.keys,
        unorderedEquals(['seq', 'time_utc', 'event', 'severity', 'bloc']),
      );
      expect(log.snapshot(), isNot(contains('PRIVATE_STATE_SERIALIZATION')));
      expect(log.snapshot(), isNot(contains('_SecretState')));
    },
  );

  test(
    'old/boot Cubit never writes to replacement and suspended scope denies',
    () async {
      preserveHooks();
      final boot = Diagnostics();
      installDiagnostics(boot);
      final bootCubit = _ProbeCubit();
      final binding = DiagnosticSessionBinding(boot);
      final a = Object();
      void scope(Object id, bool visible) => binding.update(
        identity: id,
        eligible: true,
        visible: visible,
        authorized: () => visible,
      );
      scope(a, true);
      final old = Diagnostics.active!;
      final oldCubit = _ProbeCubit();
      oldCubit.change();
      expect(rows(old), hasLength(1));
      bootCubit.change();
      expect(rows(old), hasLength(1));
      scope(a, false);
      oldCubit.change();
      expect(rows(old), isEmpty);
      scope(a, true);
      expect(rows(old), hasLength(1));
      scope(Object(), true);
      final current = Diagnostics.active!;
      oldCubit.change();
      bootCubit.change();
      expect(rows(current), isEmpty);
      final fresh = _ProbeCubit();
      fresh.change();
      expect(rows(current), hasLength(1));
      expect(old.available, false);
      await bootCubit.close();
      await oldCubit.close();
      await fresh.close();
      binding.dispose();
    },
  );

  testWidgets(
    'actual demo runtime action yields state-free rows in explicitly reviewed export',
    (t) async {
      preserveHooks();
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      const share = MethodChannel(
        'tech.restoreinternet.familiar/diagnostic_share_v1',
      );
      var sends = 0;
      List<int>? bytes;
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(share, (call) async {
        sends++;
        bytes = (call.arguments as Uint8List).toList();
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(share, null));
      Future<void> tap(String id) async {
        final target = find.byKey(Key(id));
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
      }

      installDiagnostics(Diagnostics());
      await t.pumpWidget(buildFamiliarEntry(FamiliarBuildConfig.parse()));
      await t.pumpAndSettle();
      await tap('authDemoEntry');
      await tap('authSkipDemoPin');
      await tap('nav:profile');
      await tap('profileRuntimeSettings');
      final log = Diagnostics.active!;
      log.clear();
      await tap('runtimeMode:maximum');
      expect(find.text('Selected preview: Agent'), findsOneWidget);
      final transitions = rows(log)
          .where((r) => r['bloc'] == 'RuntimeSettingsBloc')
          .toList();
      // Pending and completed preview state only; no selected mode or payload.
      expect(transitions, hasLength(2));
      for (final row in transitions) {
        expect(row['event'], 'blocTransition');
        expect(
          row.keys,
          unorderedEquals(['seq', 'time_utc', 'event', 'severity', 'bloc']),
        );
      }
      expect(log.snapshot(), isNot(contains('maximum')));
      expect(sends, 0);
      await t.pageBack();
      await t.pumpAndSettle();
      await tap('profileDiagnostics');
      final preview = t
          .widget<SelectableText>(find.byKey(const Key('diagnosticsPreview')))
          .data!;
      expect(preview, contains('RuntimeSettingsBloc'));
      expect(sends, 0);
      await tap('diagnosticsShare');
      expect(sends, 1);
      expect(bytes, utf8.encode(preview));
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
      expect(log.available, false);
    },
  );
}
