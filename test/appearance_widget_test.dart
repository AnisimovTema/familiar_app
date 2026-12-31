import 'package:familiar/app/app.dart';
import 'package:familiar/features/appearance/presentation/appearance_cubit.dart';
import 'package:familiar/features/auth/presentation/auth_bloc.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/diagnostics/data/diagnostic_observers.dart';
import 'package:familiar/features/diagnostics/domain/diagnostics.dart';
import 'package:familiar/features/projects/presentation/workspace_bloc.dart';
import 'package:familiar/shared/presentation/familiar_editorial.dart';
import 'package:familiar/shared/presentation/glass_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

Finder key(String name) => find.byKey(Key(name));
Future<void> tap(WidgetTester t, String name) async {
  await t.ensureVisible(key(name));
  await t.pumpAndSettle();
  await t.tap(key(name));
  await t.pumpAndSettle();
}

void viewport(WidgetTester t, Size size) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

Future<void> start(WidgetTester t, {bool pin = false}) async {
  await t.pumpWidget(FamiliarApp(repository: DemoChatRepository()));
  await t.pumpAndSettle();
  await tap(t, 'authDemoEntry');
  if (pin) {
    await t.enterText(key('authPin'), '123456');
    await tap(t, 'authPinSubmit');
    await t.enterText(key('authPin'), '123456');
    await tap(t, 'authPinSubmit');
  } else {
    await tap(t, 'authSkipDemoPin');
  }
}

Brightness current(WidgetTester t) =>
    Theme.of(t.element(find.byType(GlassNavigation))).brightness;
AppearanceMode mode(WidgetTester t) =>
    t.element(find.byType(GlassNavigation)).read<AppearanceCubit>().state;

void main() {
  test(
    'appearance preference changes only local state, same value is no-op',
    () async {
      final c = AppearanceCubit();
      final changes = <AppearanceMode>[];
      final listen = c.stream.listen(changes.add);
      expect(c.state, AppearanceMode.system);
      c.select(AppearanceMode.dark);
      c.select(AppearanceMode.dark);
      c.select(AppearanceMode.light);
      c.select(AppearanceMode.system);
      await c.close();
      c.select(AppearanceMode.dark);
      expect(changes, [
        AppearanceMode.dark,
        AppearanceMode.light,
        AppearanceMode.system,
      ]);
      await listen.cancel();
    },
  );

  testWidgets(
    'actual profile theme selection preserves active project chat, history, draft, auth, navigator and route',
    (t) async {
      viewport(t, const Size(390, 844));
      final d = t.platformDispatcher;
      d.platformBrightnessTestValue = Brightness.light;
      addTearDown(d.clearPlatformBrightnessTestValue);
      final oldFlutter = FlutterError.onError;
      final oldPlatform = d.onError;
      final oldObserver = Bloc.observer;
      addTearDown(() {
        FlutterError.onError = oldFlutter;
        d.onError = oldPlatform;
        Bloc.observer = oldObserver;
        Diagnostics.active = null;
      });
      installDiagnostics(Diagnostics());
      await start(t);
      final ring = Diagnostics.active!;
      await tap(t, 'workspaceOpen');
      await tap(t, 'workspaceToggle:demo-project-library');
      await tap(t, 'workspaceChat:demo-library-reading');
      await t.enterText(key('chatInput'), 'Synthetic history');
      await t.pump();
      await t.tap(key('chatSend'));
      await t.pump(const Duration(milliseconds: 250));
      await t.pumpAndSettle();
      expect(find.text('Synthetic history'), findsOneWidget);
      await t.enterText(key('chatInput'), 'Unsent synthetic draft');
      await t.pump();
      final auth = t.element(find.byType(GlassNavigation)).read<AuthBloc>();
      final workspace = t
          .element(find.byType(GlassNavigation))
          .read<WorkspaceBloc>();
      final session = auth.state.session;
      final nav = Navigator.of(t.element(find.byType(GlassNavigation)));
      final route = ModalRoute.of(t.element(find.byType(GlassNavigation)));
      final observer = t
          .widget<MaterialApp>(find.byType(MaterialApp))
          .navigatorObservers!
          .single;
      await tap(t, 'nav:profile');
      await tap(t, 'appearance:dark');
      expect(mode(t), AppearanceMode.dark);
      expect(current(t), Brightness.dark);
      expect(
        t.widget<GlassNavigation>(find.byType(GlassNavigation)).selectedIndex,
        2,
      );
      expect(
        t.element(find.byType(GlassNavigation)).read<AuthBloc>(),
        same(auth),
      );
      expect(auth.state.session, same(session));
      expect(Diagnostics.active, same(ring));
      expect(ring.available, true);
      expect(
        ModalRoute.of(t.element(find.byType(GlassNavigation))),
        same(route),
      );
      expect(
        t.element(find.byType(GlassNavigation)).read<WorkspaceBloc>(),
        same(workspace),
      );
      expect(Navigator.of(t.element(find.byType(GlassNavigation))), same(nav));
      expect(
        t
            .widget<MaterialApp>(find.byType(MaterialApp))
            .navigatorObservers!
            .single,
        same(observer),
      );
      expect(
        t.widget<FamiliarEditorialChoice>(key('appearance:dark')).selected,
        true,
      );
      await tap(t, 'nav:chat');
      expect(key('activeChat:demo-library-reading'), findsOneWidget);
      expect(find.text('Synthetic history'), findsOneWidget);
      expect(find.text('Unsent synthetic draft'), findsOneWidget);
      await tap(t, 'nav:profile');
      expect(
        t.widget<FamiliarEditorialChoice>(key('appearance:dark')).selected,
        true,
      );
      await tap(t, 'appearance:light');
      expect(current(t), Brightness.light);
      d.platformBrightnessTestValue = Brightness.dark;
      await t.pumpAndSettle();
      expect(current(t), Brightness.light);
      await tap(t, 'appearance:system');
      expect(current(t), Brightness.dark);
      d.platformBrightnessTestValue = Brightness.light;
      await t.pumpAndSettle();
      expect(current(t), Brightness.light);
      expect(find.text('Until app restart · not saved'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'PIN lock and sign-out reject stale profile controls, same process preference survives; fresh root resets to system',
    (t) async {
      viewport(t, const Size(390, 844));
      await start(t, pin: true);
      await tap(t, 'nav:profile');
      await tap(t, 'appearance:dark');
      final stale = t
          .widget<FamiliarEditorialChoice>(key('appearance:light'))
          .onSelected!;
      final preference = t
          .element(find.byType(GlassNavigation))
          .read<AppearanceCubit>();
      await tap(t, 'authLockNow');
      expect(key('appearance:light'), findsNothing);
      stale(true);
      expect(preference.state, AppearanceMode.dark);
      await t.enterText(key('authPin'), '123456');
      await tap(t, 'authPinSubmit');
      await tap(t, 'nav:profile');
      final staleSignout = t
          .widget<FamiliarEditorialChoice>(key('appearance:light'))
          .onSelected!;
      await tap(t, 'authProfileSignOut');
      staleSignout(true);
      expect(preference.state, AppearanceMode.dark);
      expect(
        t.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
      expect(preference.isClosed, true);
      await start(t);
      expect(mode(t), AppearanceMode.system);
      staleSignout(true);
      expect(mode(t), AppearanceMode.system);
      expect(t.takeException(), isNull);
    },
  );

  for (final size in [const Size(320, 640), const Size(820, 900)]) {
    testWidgets(
      'Russian large text accessible actual appearance at ${size.width}',
      (t) async {
        viewport(t, size);
        final d = t.platformDispatcher;
        d.localesTestValue = [const Locale('ru')];
        d.platformBrightnessTestValue = Brightness.dark;
        d.textScaleFactorTestValue = 1.5;
        addTearDown(d.clearLocalesTestValue);
        addTearDown(d.clearPlatformBrightnessTestValue);
        addTearDown(d.clearTextScaleFactorTestValue);
        await start(t);
        await tap(t, 'nav:profile');
        await tap(t, 'appearance:light');
        expect(current(t), Brightness.light);
        expect(find.text('Оформление'), findsOneWidget);
        expect(
          find.text('До перезапуска приложения · не сохраняется'),
          findsOneWidget,
        );
        final choice = key('appearance:light');
        expect(t.getSize(choice).height, greaterThanOrEqualTo(48));
        expect(t.widget<FamiliarEditorialChoice>(choice).selected, true);
        await tap(t, 'appearance:dark');
        expect(current(t), Brightness.dark);
        await tap(t, 'appearance:system');
        expect(current(t), Brightness.dark);
        expect(t.takeException(), isNull);
      },
    );
  }
}
