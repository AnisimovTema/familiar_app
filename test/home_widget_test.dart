import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/home/data/demo_home_feed_repository.dart';
import 'package:familiar/features/home/domain/home_feed.dart';
import 'package:familiar/features/home/presentation/home_bloc.dart';
import 'package:familiar/features/home/presentation/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

Finder _key(String key) => find.byKey(Key(key));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<HomeBloc> _home(
  WidgetTester tester, {
  VoidCallback? onOpenChat,
  bool dark = false,
}) async {
  final bloc = HomeBloc(
    DemoHomeFeedRepository(),
    now: () => DateTime(2026, 12, 30),
  )..add(const HomeStarted());
  addTearDown(bloc.close);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
      home: Scaffold(
        body: BlocProvider.value(
          value: bloc,
          child: HomeScreen(onOpenChat: onOpenChat ?? () {}),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return bloc;
}

void main() {
  testWidgets(
    'normal phone shows compact attention and complete demo disclosure',
    (tester) async {
      _size(tester, const Size(390, 844));
      await _home(tester);
      expect(tester.getSize(_key('feedGroup:attention')).height, lessThan(360));
      await tester.ensureVisible(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.text('Today').hitTestable(), findsOneWidget);
      expect(
        find.text('No notification was scheduled or sent.'),
        findsOneWidget,
      );
      await _tap(tester, _key('feedItem:demo-attention-reminder'));
      expect(find.text('No notification was scheduled or sent.'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('phone 390 quick widgets use two columns without overflow', (
    tester,
  ) async {
    _size(tester, const Size(390, 844));
    await _home(tester);
    final timer = _key('quickWidget:timer');
    final stopwatch = _key('quickWidget:stopwatch');
    await tester.ensureVisible(timer);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(timer).dy, tester.getTopLeft(stopwatch).dy);
    expect(
      tester.getTopLeft(timer).dx,
      lessThan(tester.getTopLeft(stopwatch).dx),
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('large text switches narrow quick widgets to one column', (
    tester,
  ) async {
    _size(tester, const Size(390, 844));
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _home(tester);
    final timer = _key('quickWidget:timer');
    final stopwatch = _key('quickWidget:stopwatch');
    await tester.ensureVisible(timer);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(timer).dx, tester.getTopLeft(stopwatch).dx);
    expect(
      tester.getTopLeft(timer).dy,
      lessThan(tester.getTopLeft(stopwatch).dy),
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'narrow overview retains mandatory attention, expands recent and paginates',
    (tester) async {
      _size(tester, const Size(320, 640));
      final bloc = await _home(tester);
      expect(find.text('Overview'), findsOneWidget);
      expect(find.text('Needs attention'), findsOneWidget);
      expect(_key('feedToggle:attention'), findsNothing);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('Recent'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tap(tester, _key('feedToggle:recent'));
      expect(bloc.state.groups[FeedGroup.recent]!.items, hasLength(20));
      await _tap(tester, _key('feedMore:recent'));
      expect(bloc.state.groups[FeedGroup.recent]!.items, hasLength(26));
      expect(_key('feedMore:recent'), findsNothing);
      await _tap(tester, _key('feedToggle:recent'));
      expect(bloc.state.groups[FeedGroup.recent]!.expanded, isFalse);
      expect(_key('feedItem:demo-history-0'), findsNothing);
      expect(_key('feedGroup:attention'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tablet dark layout places quick widgets in columns and previews remain synthetic',
    (tester) async {
      _size(tester, const Size(820, 900));
      var opened = 0;
      await _home(tester, dark: true, onOpenChat: () => opened++);
      final timer = _key('quickWidget:timer');
      final stopwatch = _key('quickWidget:stopwatch');
      await tester.ensureVisible(timer);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(timer).dy, tester.getTopLeft(stopwatch).dy);
      expect(
        tester.getTopLeft(timer).dx,
        lessThan(tester.getTopLeft(stopwatch).dx),
      );
      await _tap(tester, timer);
      expect(
        find.text(
          'Widget preview only. No timer is running and no notification is scheduled.',
        ),
        findsOneWidget,
      );
      await _tap(tester, find.text('Close'));
      await _tap(tester, _key('quickWidget:weather'));
      expect(
        find.text(
          'Synthetic sample. No weather or location data was requested.',
        ),
        findsOneWidget,
      );
      await _tap(tester, find.text('Close'));
      await _tap(tester, _key('feedItem:demo-attention-proposal'));
      await _tap(tester, _key('quickWidget:chat'));
      expect(opened, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'customize hides, adds and reorders widgets without hiding attention',
    (tester) async {
      _size(tester, const Size(375, 750));
      final bloc = await _home(tester);
      await _tap(tester, _key('quickEdit'));
      await _tap(tester, _key('quickHide:timer'));
      expect(bloc.state.widgets, isNot(contains(QuickWidgetKind.timer)));
      await _tap(tester, _key('quickAdd:timer'));
      expect(bloc.state.widgets.last, QuickWidgetKind.timer);
      await _tap(tester, _key('quickUp:timer'));
      expect(bloc.state.widgets[2], QuickWidgetKind.timer);
      await _tap(tester, _key('quickDone'));
      expect(_key('quickWidget:timer'), findsOneWidget);
      expect(_key('feedGroup:attention'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'home configuration survives tabs and PIN lock within the same demo session',
    (tester) async {
      _size(tester, const Size(480, 800));
      await tester.pumpWidget(FamiliarApp(repository: DemoChatRepository()));
      await tester.pumpAndSettle();
      await _tap(tester, _key('authDemoEntry'));
      await tester.enterText(_key('authPin'), '123456');
      await _tap(tester, _key('authPinSubmit'));
      await tester.enterText(_key('authPin'), '123456');
      await _tap(tester, _key('authPinSubmit'));
      await _tap(tester, find.byKey(const Key('nav:home')));
      await _tap(tester, _key('quickEdit'));
      await _tap(tester, _key('quickHide:timer'));
      await _tap(tester, _key('quickDone'));
      expect(_key('quickWidget:timer'), findsNothing);
      await _tap(tester, find.byKey(const Key('nav:chat')));
      await _tap(tester, find.byKey(const Key('nav:home')));
      expect(_key('quickWidget:timer'), findsNothing);
      await _tap(tester, find.byKey(const Key('nav:profile')));
      await _tap(tester, _key('authLockNow'));
      expect(find.text('Familiar is locked'), findsOneWidget);
      expect(_key('feedGroup:attention'), findsNothing);
      await tester.enterText(_key('authPin'), '123456');
      await _tap(tester, _key('authPinSubmit'));
      await _tap(tester, find.byKey(const Key('nav:home')));
      expect(_key('quickWidget:timer'), findsNothing);
      expect(_key('feedGroup:attention'), findsOneWidget);
    },
  );

  testWidgets(
    'wide layout uses a centered maximum width and four quick cards',
    (tester) async {
      _size(tester, const Size(1200, 900));
      await _home(tester);
      final timer = _key('quickWidget:timer');
      final chat = _key('quickWidget:chat');
      await tester.ensureVisible(timer);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(timer).dy, tester.getTopLeft(chat).dy);
      expect(tester.getTopLeft(timer).dx, greaterThan(0));
      expect(tester.getBottomRight(chat).dx, lessThan(1200));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('background lock dismisses an open home preview overlay', (
    tester,
  ) async {
    _size(tester, const Size(480, 800));
    await tester.pumpWidget(FamiliarApp(repository: DemoChatRepository()));
    await tester.pumpAndSettle();
    await _tap(tester, _key('authDemoEntry'));
    await tester.enterText(_key('authPin'), '123456');
    await _tap(tester, _key('authPinSubmit'));
    await tester.enterText(_key('authPin'), '123456');
    await _tap(tester, _key('authPinSubmit'));
    await _tap(tester, _key('nav:home'));
    await _tap(tester, _key('quickWidget:timer'));
    expect(
      find.text(
        'Widget preview only. No timer is running and no notification is scheduled.',
      ),
      findsOneWidget,
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Familiar is locked'), findsOneWidget);
    expect(
      find.text(
        'Widget preview only. No timer is running and no notification is scheduled.',
      ),
      findsNothing,
    );
    expect(_key('feedGroup:attention'), findsNothing);
  });
}
