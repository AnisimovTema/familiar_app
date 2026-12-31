import 'dart:async';
import 'dart:convert';

import 'package:familiar/app/build_config.dart';
import 'package:familiar/app/auth_gate.dart';
import 'package:familiar/features/auth/data/demo_auth_repository.dart';
import 'package:familiar/features/auth/data/demo_pin_protection_repository.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/home/data/demo_home_feed_repository.dart';
import 'package:familiar/shared/presentation/glass_navigation.dart';
import 'package:familiar/app/build_entry.dart';
import 'package:familiar/features/auth/presentation/auth_bloc.dart';
import 'package:familiar/features/diagnostics/data/diagnostic_observers.dart';
import 'package:familiar/features/diagnostics/domain/diagnostic_session_binding.dart';
import 'package:familiar/features/diagnostics/domain/diagnostics.dart';
import 'package:familiar/features/diagnostics/presentation/diagnostic_screen.dart';
import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class DeferredFixtureBloc extends Bloc<AuthEvent, int> {
  DeferredFixtureBloc(this.waitFor) : super(0) {
    on<AuthEvent>((event, emit) async {
      await waitFor;
      emit(1);
    });
  }
  final Future<void> waitFor;
  void reportSyntheticError() =>
      addError(StateError('private'), StackTrace.current);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const share = MethodChannel(
    'tech.restoreinternet.familiar/diagnostic_share_v1',
  );
  void preserveHooks() {
    final old = FlutterError.onError,
        platform = PlatformDispatcher.instance.onError;
    final observer = Bloc.observer;
    addTearDown(() {
      FlutterError.onError = old;
      PlatformDispatcher.instance.onError = platform;
      Bloc.observer = observer;
      Diagnostics.active = null;
    });
  }

  Future<void> tap(WidgetTester t, String key) async {
    final target = find.byKey(Key(key));
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  Future<void> startDemo(WidgetTester t) async {
    await tap(t, 'authDemoEntry');
    await tap(t, 'authSkipDemoPin');
  }

  test('boot, unsupported owner, same identity lock and replacement are strictly partitioned', () {
    final boot = Diagnostics();
    Diagnostics.active = boot;
    boot.record(DiagnosticEvent.startup);
    final binding = DiagnosticSessionBinding(boot);
    final a = Object(), b = Object();
    var allowed = false;
    binding.update(
      identity: a,
      eligible: false,
      visible: true,
      authorized: () => true,
    );
    expect(Diagnostics.active, isNull);
    expect(boot.available, false);
    binding.update(
      identity: a,
      eligible: true,
      visible: true,
      authorized: () => allowed,
    );
    final first = Diagnostics.active!;
    expect(first.available, false);
    first.record(DiagnosticEvent.tabChat);
    allowed = true;
    first.record(DiagnosticEvent.tabHome);
    expect(first.snapshot(), contains('tabHome'));
    expect(first.snapshot(), isNot(contains('tabChat')));
    expect(first.snapshot(), isNot(contains('startup')));
    final revision = first.reviewRevision;
    binding.update(
      identity: a,
      eligible: true,
      visible: false,
      authorized: () => allowed,
    );
    expect(first.available, false);
    expect(first.snapshot(), isNot(contains('tabHome')));
    expect(first.canReview(revision), false);
    first.record(DiagnosticEvent.tabChat);
    binding.update(
      identity: a,
      eligible: true,
      visible: true,
      authorized: () => allowed,
    );
    expect(Diagnostics.active, same(first));
    expect(first.snapshot(), contains('tabHome'));
    expect(first.snapshot(), isNot(contains('tabChat')));
    expect(first.canReview(revision), false);
    binding.update(
      identity: b,
      eligible: true,
      visible: true,
      authorized: () => true,
    );
    final second = Diagnostics.active!;
    expect(second, isNot(same(first)));
    expect(first.available, false);
    expect(first.snapshot(), isNot(contains('tabHome')));
    first.record(DiagnosticEvent.tabChat);
    second.record(DiagnosticEvent.tabProfile);
    expect(second.snapshot(), contains('tabProfile'));
    expect(second.snapshot(), isNot(contains('tabHome')));
    expect(second.snapshot(), contains('"seq":1'));
    binding.dispose();
    expect(Diagnostics.active, isNull);
    expect(second.available, false);
  });
  test('unexpected logger install replacement cannot keep retired account report accessible', () {
    preserveHooks();
    final boot = Diagnostics();
    installDiagnostics(boot);
    final binding = DiagnosticSessionBinding(boot);
    final id = Object();
    binding.update(
      identity: id,
      eligible: true,
      visible: true,
      authorized: () => true,
    );
    final old = Diagnostics.active!;
    old.record(DiagnosticEvent.tabHome);
    final review = old.reviewRevision;
    final replacement = Diagnostics();
    installDiagnostics(replacement);
    expect(old.canReview(review), false);
    expect(old.snapshot(), isNot(contains('tabHome')));
    binding.update(
      identity: id,
      eligible: true,
      visible: true,
      authorized: () => true,
    );
    expect(Diagnostics.active, same(replacement));
    expect(replacement.snapshot(), isNot(contains('tabHome')));
    binding.dispose();
    expect(Diagnostics.active, same(replacement));
  });
  test(
    'late old bloc transition and error cannot be attributed to new session',
    () async {
      preserveHooks();
      final boot = Diagnostics();
      installDiagnostics(boot);
      final binding = DiagnosticSessionBinding(boot);
      final a = Object();
      binding.update(
        identity: a,
        eligible: true,
        visible: true,
        authorized: () => true,
      );
      final old = Diagnostics.active!;
      final gate = Completer<void>();
      final stale = DeferredFixtureBloc(gate.future);
      stale.add(const AuthDemoRequested());
      await Future<void>.delayed(Duration.zero);
      expect(old.snapshot(), contains('AuthDemoRequested'));
      binding.update(
        identity: Object(),
        eligible: true,
        visible: true,
        authorized: () => true,
      );
      final current = Diagnostics.active!;
      final fresh = DeferredFixtureBloc(Future<void>.value());
      fresh.add(const AuthStarted());
      await Future<void>.delayed(Duration.zero);
      gate.complete();
      await Future<void>.delayed(Duration.zero);
      stale.reportSyntheticError();
      await stale.close();
      await fresh.close();
      expect(current.snapshot(), contains('AuthStarted'));
      expect(current.snapshot(), isNot(contains('AuthDemoRequested')));
      expect(current.snapshot(), isNot(contains('blocError')));
      expect(old.available, false);
      binding.dispose();
    },
  );
  testWidgets(
    'in-flight reviewed share cannot publish late status or allow stale copy on suspension',
    (t) async {
      final log = Diagnostics();
      log.record(DiagnosticEvent.tabHome);
      final channel = t.binding.defaultBinaryMessenger;
      final pending = Completer<bool>();
      var shares = 0, copies = 0;
      channel.setMockMethodCallHandler(share, (call) {
        shares++;
        return pending.future;
      });
      channel.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copies++;
        return null;
      });
      addTearDown(() {
        channel.setMockMethodCallHandler(share, null);
        channel.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      await t.pumpWidget(MaterialApp(home: DiagnosticScreen(log: log)));
      final staleCopy = t
          .widget<FamiliarButton>(find.byKey(const Key('diagnosticsCopy')))
          .onPressed!;
      await t.tap(find.byKey(const Key('diagnosticsShare')));
      await t.pump();
      expect(shares, 1);
      log.scopeAccess(visible: false, authorized: () => false);
      await t.pump();
      expect(find.byKey(const Key('diagnosticsUnavailable')), findsOneWidget);
      expect(find.byKey(const Key('diagnosticsPreview')), findsNothing);
      staleCopy();
      await t.pump();
      expect(copies, 0);
      pending.complete(false);
      await t.pumpAndSettle();
      expect(find.textContaining('Could not open'), findsNothing);
      log.scopeAccess(visible: true, authorized: () => true);
      await t.pump();
      expect(find.byKey(const Key('diagnosticsReviewExpired')), findsOneWidget);
      expect(
        t
            .widget<FamiliarButton>(find.byKey(const Key('diagnosticsShare')))
            .onPressed,
        isNull,
      );
      expect(
        t
            .widget<FamiliarButton>(find.byKey(const Key('diagnosticsCopy')))
            .onPressed,
        isNull,
      );
      await tap(t, 'diagnosticsRefresh');
      expect(find.byKey(const Key('diagnosticsPreview')), findsOneWidget);
      expect(shares, 1);
      expect(copies, 0);
      staleCopy();
      await t.pump();
      expect(copies, 0);
      await tap(t, 'diagnosticsCopy');
      expect(copies, 1);
    },
  );
  testWidgets(
    'external clear invalidates already reviewed report and stale callback',
    (t) async {
      final log = Diagnostics();
      log.record(DiagnosticEvent.tabHome);
      var copies = 0;
      final channel = t.binding.defaultBinaryMessenger;
      channel.setMockMethodCallHandler(SystemChannels.platform, (c) async {
        if (c.method == 'Clipboard.setData') copies++;
        return null;
      });
      addTearDown(
        () => channel.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await t.pumpWidget(MaterialApp(home: DiagnosticScreen(log: log)));
      final stale = t
          .widget<FamiliarButton>(find.byKey(const Key('diagnosticsCopy')))
          .onPressed!;
      log.clear();
      stale();
      await t.pump();
      expect(copies, 0);
      expect(find.byKey(const Key('diagnosticsReviewExpired')), findsOneWidget);
      await tap(t, 'diagnosticsRefresh');
      final text = t
          .widget<SelectableText>(find.byKey(const Key('diagnosticsPreview')))
          .data!;
      expect((jsonDecode(text)['entries'] as List), isEmpty);
    },
  );
  testWidgets(
    'actual demo root signs out from a visible diagnostic route and reenters fresh',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      preserveHooks();
      final boot = Diagnostics();
      installDiagnostics(boot);
      await t.pumpWidget(buildFamiliarEntry(FamiliarBuildConfig.parse()));
      await t.pumpAndSettle();
      await startDemo(t);
      final a = Diagnostics.active!;
      a.record(DiagnosticEvent.tabChat);
      await tap(t, 'nav:profile');
      final tile = find.byKey(const Key('profileDiagnostics'));
      await t.ensureVisible(tile);
      final auth = t.element(tile).read<AuthBloc>();
      await tap(t, 'profileDiagnostics');
      expect(find.byKey(const Key('diagnosticsPreview')), findsOneWidget);
      expect(boot.available, false);
      auth.add(const AuthSignOutRequested());
      await t.pumpAndSettle();
      expect(find.byKey(const Key('diagnosticsPreview')), findsNothing);
      expect(a.available, false);
      expect(a.snapshot(), isNot(contains('tabChat')));
      expect(Diagnostics.active, isNull);
      await startDemo(t);
      final b = Diagnostics.active!;
      expect(b, isNot(same(a)));
      expect(b.snapshot(), isNot(contains('tabChat')));
      await tap(t, 'nav:profile');
      await tap(t, 'profileDiagnostics');
      expect(find.byKey(const Key('diagnosticsPreview')), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
      expect(Diagnostics.active, isNull);
      expect(b.available, false);
    },
  );
  testWidgets(
    'actual demo background immediately hides preview and requires new review on resume',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      preserveHooks();
      installDiagnostics(Diagnostics());
      await t.pumpWidget(buildFamiliarEntry(FamiliarBuildConfig.parse()));
      await t.pumpAndSettle();
      await startDemo(t);
      final session = Diagnostics.active!;
      await tap(t, 'nav:profile');
      await tap(t, 'profileDiagnostics');
      expect(find.byKey(const Key('diagnosticsPreview')), findsOneWidget);
      final revision = session.reviewRevision;
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pumpAndSettle();
      expect(session.available, false);
      expect(session.canReview(revision), false);
      expect(find.byKey(const Key('diagnosticsPreview')), findsNothing);
      expect(find.byKey(const Key('diagnosticsUnavailable')), findsOneWidget);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pumpAndSettle();
      expect(session.available, false);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(Diagnostics.active, same(session));
      expect(session.available, true);
      expect(find.byKey(const Key('diagnosticsReviewExpired')), findsOneWidget);
      await tap(t, 'diagnosticsRefresh');
      expect(find.byKey(const Key('diagnosticsPreview')), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    },
  );
  testWidgets(
    'stale tab callback after actual signout cannot write or setState in next demo',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final old = FlutterError.onError,
          platform = PlatformDispatcher.instance.onError,
          observer = Bloc.observer;
      addTearDown(() {
        FlutterError.onError = old;
        PlatformDispatcher.instance.onError = platform;
        Bloc.observer = observer;
        Diagnostics.active = null;
      });
      installDiagnostics(Diagnostics());
      await t.pumpWidget(buildFamiliarEntry(FamiliarBuildConfig.parse()));
      await t.pumpAndSettle();
      Future<void> tap(String key) async {
        final target = find.byKey(Key(key));
        await t.ensureVisible(target);
        await t.tap(target);
        await t.pumpAndSettle();
      }

      await tap('authDemoEntry');
      await tap('authSkipDemoPin');
      final a = Diagnostics.active!;
      final stale = t
          .widget<GlassNavigation>(find.byType(GlassNavigation))
          .onSelected;
      final auth = t.element(find.byType(GlassNavigation)).read<AuthBloc>();
      auth.add(const AuthSignOutRequested());
      await t.pumpAndSettle();
      await tap('authDemoEntry');
      await tap('authSkipDemoPin');
      final b = Diagnostics.active!;
      expect(b, isNot(same(a)));
      expect(b.snapshot(), isNot(contains('tabHome')));
      Object? error;
      try {
        stale(0);
      } catch (e) {
        error = e;
      }
      expect(b.snapshot(), isNot(contains('tabHome')));
      expect(error, isNull);
      await tap('nav:home');
      expect(b.snapshot(), contains('tabHome'));
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    },
  );
  testWidgets(
    'actual auth provider replacement retires ring and masks prior review',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final old = FlutterError.onError,
          platform = PlatformDispatcher.instance.onError,
          obs = Bloc.observer;
      addTearDown(() {
        FlutterError.onError = old;
        PlatformDispatcher.instance.onError = platform;
        Bloc.observer = obs;
        Diagnostics.active = null;
      });
      installDiagnostics(Diagnostics());
      final a = AuthBloc(
        DemoAuthRepository(),
        DemoPinProtectionRepository(),
        UnavailableBiometricRepository(),
      );
      final b = AuthBloc(
        DemoAuthRepository(),
        DemoPinProtectionRepository(),
        UnavailableBiometricRepository(),
      );
      final gate = AuthGate(
        repository: DemoChatRepository(),
        homeFeedRepository: DemoHomeFeedRepository(),
        unlockedChild: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                final log = Diagnostics.active!;
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => DiagnosticScreen(log: log),
                  ),
                );
              },
              child: const Text('Open log'),
            ),
          ),
        ),
      );
      Widget host(AuthBloc bloc) => MaterialApp(
        home: BlocProvider<AuthBloc>.value(value: bloc, child: gate),
      );
      await t.pumpWidget(host(a));
      a.add(const AuthStarted());
      await t.pumpAndSettle();
      a.add(const AuthDemoRequested());
      await t.pumpAndSettle();
      a.add(const AuthSkipDemoPin());
      await t.pumpAndSettle();
      expect(a.state.stage, AuthStage.unlocked);
      final ring = Diagnostics.active!;
      ring.record(DiagnosticEvent.tabHome);
      await t.tap(find.text('Open log'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('diagnosticsPreview')), findsOneWidget);
      final staleCopy = t
          .widget<FamiliarButton>(find.byKey(const Key('diagnosticsCopy')))
          .onPressed!;
      final channel = t.binding.defaultBinaryMessenger;
      var copies = 0;
      channel.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copies++;
        return null;
      });
      addTearDown(
        () => channel.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      b.add(const AuthStarted());
      await t.pumpAndSettle();
      expect(b.state.stage, AuthStage.signedOut);
      await t.pumpWidget(host(b));
      await t.pumpAndSettle();
      expect(a.state.stage, AuthStage.unlocked);
      expect(Diagnostics.active, isNull);
      expect(ring.available, false);
      expect(find.byKey(const Key('diagnosticsPreview')), findsNothing);
      expect(find.byKey(const Key('diagnosticsUnavailable')), findsOneWidget);
      expect(ring.snapshot(), isNot(contains('tabHome')));
      expect(t.takeException(), isNull);
      b.add(const AuthDemoRequested());
      await t.pumpAndSettle();
      b.add(const AuthSkipDemoPin());
      await t.pumpAndSettle();
      expect(Diagnostics.active, isNotNull);
      expect(Diagnostics.active, isNot(same(ring)));
      final current = Diagnostics.active!;
      expect(current.snapshot(), isNot(contains('tabHome')));
      staleCopy();
      await t.pumpAndSettle();
      expect(copies, 0);
      a.add(const AuthSignOutRequested());
      await t.pumpAndSettle();
      expect(Diagnostics.active, same(current));
      expect(current.available, true);
      expect(t.takeException(), isNull);
      expect(find.byKey(const Key('diagnosticsPreview')), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
      await t.runAsync(() async {
        await a.close();
        await b.close();
      });
    },
  );
}
