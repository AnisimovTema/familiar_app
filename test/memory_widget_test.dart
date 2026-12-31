import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/memory/data/demo_memory_repository.dart';
import 'package:familiar/features/memory/domain/memory.dart';
import 'package:familiar/features/memory/presentation/memory_bloc.dart';
import 'package:familiar/features/memory/presentation/memory_graph_screen.dart';
import 'package:familiar/features/memory/presentation/memory_screen.dart';
import 'package:familiar/shared/presentation/glass_feature_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

Finder key(String name) => find.byKey(Key(name));
Future<void> tap(WidgetTester tester, String name) async {
  await tester.ensureVisible(key(name));
  await tester.pumpAndSettle();
  await tester.tap(key(name));
  await tester.pumpAndSettle();
}

void size(WidgetTester tester, Size value) {
  tester.view.physicalSize = value;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> demo(WidgetTester tester, {bool pin = false}) async {
  await tester.pumpWidget(FamiliarApp(repository: DemoChatRepository()));
  await tester.pumpAndSettle();
  await tap(tester, 'authDemoEntry');
  if (pin) {
    await tester.enterText(key('authPin'), '123456');
    await tap(tester, 'authPinSubmit');
    await tester.enterText(key('authPin'), '123456');
    await tap(tester, 'authPinSubmit');
  } else {
    await tap(tester, 'authSkipDemoPin');
  }
  await tap(tester, 'nav:profile');
  await tap(tester, 'profileMemory');
}

Future<MemoryBloc> list(WidgetTester tester, {bool dark = false}) async {
  final bloc = MemoryBloc(
    DemoMemoryRepository(now: () => DateTime(2026, 12, 30, 12)),
  )..add(const MemoryStarted());
  addTearDown(bloc.close);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
      home: BlocProvider.value(
        value: bloc,
        child: const MemoryDevelopmentScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return bloc;
}

void main() {
  testWidgets(
    '320px four ordered tiles and pagination with collapse and fast top',
    (tester) async {
      size(tester, const Size(320, 640));
      final bloc = await list(tester);
      final graph = key('memoryGraphTile'),
          skills = key('memorySkillsTile'),
          training = key('memoryTrainingTile'),
          memory = key('memoryListToggle');
      expect(
        tester.getTopLeft(graph).dy,
        lessThan(tester.getTopLeft(skills).dy),
      );
      expect(
        tester.getTopLeft(skills).dy,
        lessThan(tester.getTopLeft(training).dy),
      );
      expect(
        tester.getTopLeft(training).dy,
        lessThan(tester.getTopLeft(memory).dy),
      );
      expect(tester.widget<FamiliarTile>(skills).enabled, isFalse);
      expect(tester.widget<FamiliarTile>(training).enabled, isFalse);
      expect(bloc.state.items, hasLength(20));
      await tap(tester, 'memoryMore');
      expect(bloc.state.items, hasLength(40));
      await tap(tester, 'memoryMore');
      expect(bloc.state.items, hasLength(43));
      expect(key('memoryMore'), findsNothing);
      final page = tester.widget<GlassFeaturePage>(
        find.byType(GlassFeaturePage),
      );
      expect(page.controller!.offset, greaterThan(0));
      await tap(tester, 'memoryTop');
      expect(page.controller!.offset, 0);
      await tap(tester, 'memoryListToggle');
      expect(bloc.state.expanded, isFalse);
      expect(key('memoryRecord:demo-memory-00'), findsNothing);
      await tap(tester, 'memoryListToggle');
      expect(bloc.state.items, hasLength(43));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'dark tablet graph real fixture stats, selection tap, rotation, zoom and accessible list',
    (tester) async {
      size(tester, const Size(820, 900));
      final bloc = await list(tester, dark: true);
      await tap(tester, 'memoryGraphTile');
      expect(find.text('Knowledge graph'), findsOneWidget);
      expect(
        find.textContaining('4 groups · 43 facts · 29 links'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Distance is not semantic similarity'),
        findsOneWidget,
      );
      final canvas = key('memoryGraphCanvas');
      await tester.ensureVisible(canvas);
      await tester.pumpAndSettle();
      final widget = tester.widget<MemoryGraphCanvas>(
        find.byType(MemoryGraphCanvas),
      );
      final nodes = projectGraph(
        widget.graph,
        widget.camera,
        tester.getSize(canvas),
      );
      final point = nodes.first.center;
      final expected = graphHitTest(nodes, point);
      await tester.tapAt(tester.getTopLeft(canvas) + point);
      await tester.pumpAndSettle();
      expect(bloc.state.selectedId, expected);
      final previous = bloc.state.camera.yaw;
      final drag = await tester.startGesture(tester.getCenter(canvas));
      for (var i = 0; i < 5; i++) {
        await drag.moveBy(const Offset(20, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect(bloc.state.camera.yaw, isNot(previous));
      await tap(tester, 'graphRotateLeft');
      final after = bloc.state.camera.yaw;
      expect(after, isNot(previous));
      for (var i = 0; i < 10; i++) {
        await tap(tester, 'graphZoomIn');
      }
      expect(bloc.state.camera.zoom, GraphCamera.maxZoom);
      expect(
        tester.widget<FamiliarIconButton>(key('graphZoomIn')).onPressed,
        isNull,
      );
      await tap(tester, 'graphReset');
      expect(bloc.state.camera.zoom, 1);
      await tester.ensureVisible(canvas);
      await tester.pumpAndSettle();
      final center = tester.getCenter(canvas);
      final left = await tester.startGesture(
        center - const Offset(24, 0),
        pointer: 11,
      );
      final right = await tester.startGesture(
        center + const Offset(24, 0),
        pointer: 12,
      );
      for (var i = 0; i < 5; i++) {
        await left.moveBy(const Offset(-10, 0));
        await right.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await left.up();
      await right.up();
      await tester.pumpAndSettle();
      expect(bloc.state.camera.zoom, greaterThan(1));
      await tap(tester, 'graphReset');
      await tap(tester, 'memoryGraphListToggle');
      await tap(tester, 'memoryGraphNode:demo-memory-00');
      expect(bloc.state.selectedId, 'demo-memory-00');
      expect(key('memoryGraphSelected'), findsOneWidget);
      await tap(tester, 'memoryGraphOpenFact');
      expect(find.text('Memory fact'), findsOneWidget);
      expect(find.text('Explicit relationships'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'phone graph pan mode, keyboard/wheel zoom and exact selected centering',
    (tester) async {
      size(tester, const Size(390, 844));
      final bloc = await list(tester, dark: true);
      await tap(tester, 'memoryGraphTile');
      final canvas = key('memoryGraphCanvas');
      await tap(tester, 'graphModePan');
      expect(key('graphPanLeft'), findsOneWidget);
      expect(key('graphRotateLeft'), findsNothing);
      await tester.ensureVisible(canvas);
      await tester.pumpAndSettle();
      final yaw = bloc.state.camera.yaw;
      final drag = await tester.startGesture(tester.getCenter(canvas));
      for (var i = 0; i < 5; i++) {
        await drag.moveBy(const Offset(15, 8));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect(bloc.state.camera.panX, greaterThan(0));
      expect(bloc.state.camera.yaw, yaw);
      final previousPan = bloc.state.camera.panY;
      await tap(tester, 'graphPanUp');
      expect(bloc.state.camera.panY, lessThan(previousPan));
      await tester.ensureVisible(canvas);
      await tester.pumpAndSettle();
      final focus = tester.widget<Focus>(key('graphKeyboardFocus')).focusNode!;
      focus.requestFocus();
      await tester.pump();
      final oldX = bloc.state.camera.panX;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(bloc.state.camera.panX, greaterThan(oldX));
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await tester.pumpAndSettle();
      expect(bloc.state.camera.zoom, greaterThan(1));
      final zoom = bloc.state.camera.zoom;
      await tester.sendEventToBinding(
        PointerScrollEvent(
          kind: PointerDeviceKind.mouse,
          position: tester.getCenter(canvas),
          scrollDelta: const Offset(0, -100),
        ),
      );
      await tester.pumpAndSettle();
      expect(bloc.state.camera.zoom, greaterThan(zoom));
      await tap(tester, 'graphModeRotate');
      expect(key('graphRotateLeft'), findsOneWidget);
      await tap(tester, 'graphRotateRight');
      expect(bloc.state.camera.yaw, isNot(yaw));
      await tap(tester, 'memoryGraphListToggle');
      await tap(tester, 'memoryGraphNode:demo-memory-00');
      expect(bloc.state.selectedId, 'demo-memory-00');
      await tap(tester, 'graphCenterSelected');
      await tester.ensureVisible(canvas);
      await tester.pumpAndSettle();
      final widget = tester.widget<MemoryGraphCanvas>(
        find.byType(MemoryGraphCanvas),
      );
      final sizeOfCanvas = tester.getSize(canvas);
      final selected = projectGraph(
        widget.graph,
        widget.camera,
        sizeOfCanvas,
      ).firstWhere((v) => v.id == 'demo-memory-00');
      expect(selected.center.dx, closeTo(sizeOfCanvas.width / 2, .01));
      expect(selected.center.dy, closeTo(sizeOfCanvas.height / 2, .01));
      expect(bloc.state.selectedId, 'demo-memory-00');
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.pumpAndSettle();
      final recentered = projectGraph(
        widget.graph,
        bloc.state.camera,
        sizeOfCanvas,
      ).firstWhere((v) => v.id == 'demo-memory-00');
      expect(recentered.center.dx, closeTo(sizeOfCanvas.width / 2, .01));
      expect(recentered.center.dy, closeTo(sizeOfCanvas.height / 2, .01));
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pumpAndSettle();
      expect(bloc.state.camera, const GraphCamera());
      expect(bloc.state.selectedId, 'demo-memory-00');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('two fingers pan and pinch without rotating the graph', (
    tester,
  ) async {
    size(tester, const Size(390, 844));
    final bloc = await list(tester);
    await tap(tester, 'memoryGraphTile');
    final canvas = key('memoryGraphCanvas');
    await tester.ensureVisible(canvas);
    await tester.pumpAndSettle();
    final center = tester.getCenter(canvas);
    final first = await tester.startGesture(
      center - const Offset(28, 0),
      pointer: 21,
    );
    final second = await tester.startGesture(
      center + const Offset(28, 0),
      pointer: 22,
    );
    for (var i = 0; i < 5; i++) {
      await first.moveBy(const Offset(5, 8));
      await second.moveBy(const Offset(15, 8));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
    expect(bloc.state.camera.zoom, greaterThan(1));
    expect(bloc.state.camera.panX, greaterThan(0));
    expect(bloc.state.camera.panY, greaterThan(0));
    expect(bloc.state.camera.yaw, closeTo(0, 1e-8));
    expect(bloc.state.camera.pitch, closeTo(0, 1e-8));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'graph viewport owns vertical drag, canceled gesture cannot select, page scrolls outside',
    (tester) async {
      size(tester, const Size(390, 844));
      final bloc = await list(tester);
      await tap(tester, 'memoryGraphTile');
      final canvas = key('memoryGraphCanvas');
      await tester.ensureVisible(canvas);
      await tester.pumpAndSettle();
      final widget = tester.widget<MemoryGraphCanvas>(
        find.byType(MemoryGraphCanvas),
      );
      final nodes = projectGraph(
        widget.graph,
        widget.camera,
        tester.getSize(canvas),
      );
      final point = tester.getTopLeft(canvas) + nodes.first.center;
      final drag = await tester.startGesture(point);
      await drag.moveBy(const Offset(0, 55));
      await tester.pump();
      await drag.cancel();
      await tester.pumpAndSettle();
      expect(bloc.state.selectedId, isNull);
      expect(bloc.state.camera.pitch, isNot(0));
      final hint = find.textContaining('Drag in the selected mode');
      await tester.ensureVisible(hint);
      await tester.pumpAndSettle();
      final scroll = tester
          .state<ScrollableState>(find.byType(Scrollable).last)
          .position;
      final old = scroll.pixels;
      expect(old, greaterThan(0));
      await tester.dragFrom(tester.getCenter(hint), const Offset(0, 120));
      await tester.pumpAndSettle();
      expect(scroll.pixels, lessThan(old));
      await tap(tester, 'graphModePan');
      await tester.ensureVisible(canvas);
      await tester.pumpAndSettle();
      final before = bloc.state.camera.pitch;
      final panY = bloc.state.camera.panY;
      final pan = await tester.startGesture(tester.getCenter(canvas));
      await pan.moveBy(const Offset(0, 42));
      await tester.pump();
      await pan.up();
      await tester.pumpAndSettle();
      expect(bloc.state.camera.panY, greaterThan(panY));
      expect(bloc.state.camera.pitch, before);
      expect(bloc.state.selectedId, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'actual profile entry review, correction, confirm forget and graph consistency',
    (tester) async {
      size(tester, const Size(390, 844));
      await demo(tester);
      await tap(tester, 'memoryRecord:demo-memory-00');
      expect(find.text('Active • explicit request'), findsOneWidget);
      expect(find.text('Not reviewed'), findsOneWidget);
      await tap(tester, 'memoryReviewConfirm');
      expect(find.text('Confirmed locally'), findsOneWidget);
      await tap(tester, 'memoryCorrect');
      await tester.enterText(
        key('memoryFactInput'),
        'Corrected synthetic fact',
      );
      await tester.enterText(key('memoryTagsInput'), 'new tag, NEW TAG');
      await tap(tester, 'memoryCorrectionSave');
      expect(find.text('Use up to eight unique short tags'), findsOneWidget);
      await tester.enterText(key('memoryTagsInput'), 'new tag, example');
      await tap(tester, 'memoryCorrectionSave');
      expect(find.text('Corrected synthetic fact'), findsOneWidget);
      expect(find.text('Corrected locally'), findsOneWidget);
      expect(find.text('#new tag'), findsOneWidget);
      await tap(tester, 'memoryForget');
      expect(find.text('Forget this demo fact?'), findsOneWidget);
      await tap(tester, 'memoryForgetCancel');
      expect(find.text('Corrected synthetic fact'), findsOneWidget);
      await tap(tester, 'memoryForget');
      await tap(tester, 'memoryForgetConfirm');
      expect(key('memoryRecord:demo-memory-00'), findsNothing);
      expect(find.textContaining('42 facts'), findsOneWidget);
      await tap(tester, 'memoryGraphTile');
      expect(find.textContaining('42 facts'), findsOneWidget);
      await tap(tester, 'memoryGraphListToggle');
      expect(key('memoryGraphNode:demo-memory-00'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PIN background closes forget dialog, preserves correction, signout clears local state',
    (tester) async {
      size(tester, const Size(390, 844));
      await demo(tester, pin: true);
      await tap(tester, 'memoryRecord:demo-memory-01');
      expect(find.text('Passive • inference'), findsOneWidget);
      expect(
        find.textContaining('Original demo inference score:'),
        findsOneWidget,
      );
      await tap(tester, 'memoryCorrect');
      await tester.enterText(key('memoryFactInput'), 'Session correction');
      await tap(tester, 'memoryCorrectionSave');
      await tap(tester, 'memoryForget');
      expect(find.byType(FamiliarDialog), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Familiar is locked'), findsOneWidget);
      expect(find.byType(FamiliarDialog), findsNothing);
      expect(find.text('Session correction'), findsNothing);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileMemory');
      expect(find.text('Session correction'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'authProfileSignOut');
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileMemory');
      expect(find.text('Session correction'), findsNothing);
      expect(key('memoryRecord:demo-memory-01'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Russian high-contrast reduced-motion graph has accessible text controls',
    (tester) async {
      size(tester, const Size(375, 750));
      final bloc = MemoryBloc(DemoMemoryRepository(russian: true))
        ..add(const MemoryStarted());
      addTearDown(bloc.close);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(highContrast: true, disableAnimations: true),
            child: child!,
          ),
          home: BlocProvider.value(
            value: bloc,
            child: const MemoryDevelopmentScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Память и развитие'), findsOneWidget);
      await tap(tester, 'memoryGraphTile');
      expect(find.text('Граф знаний'), findsOneWidget);
      expect(
        tester.widget<FamiliarIconButton>(key('graphRotateLeft')).tooltip,
        'Повернуть влево',
      );
      await tap(tester, 'memoryGraphListToggle');
      expect(
        key('memoryGraphNode:demo-memory-00').hitTestable(),
        findsOneWidget,
      );
      await tap(tester, 'memoryGraphNode:demo-memory-00');
      expect(bloc.state.selectedId, 'demo-memory-00');
      expect(find.text('Выбранный факт'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
