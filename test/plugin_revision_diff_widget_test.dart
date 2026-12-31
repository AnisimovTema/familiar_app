import 'package:familiar/features/plugins/data/demo_plugin_catalog_repository.dart';
import 'package:familiar/features/plugins/domain/plugin_catalog.dart';
import 'package:familiar/features/plugins/presentation/plugin_revision_diff_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plugin_catalog_widget_test.dart' show openPlugins;
import 'workspace_widget_test.dart' show enter, key, size, tap;

Future<void> openDiff(WidgetTester tester) async {
  await enter(tester);
  await openPlugins(tester);
  await tap(tester, 'pluginVersion:note_outline@1.0.0#2');
  await tap(tester, 'pluginCompareOpen');
  expect(find.byType(PluginRevisionDiffScreen), findsOneWidget);
}

void main() {
  for (final config in [
    (const Size(320, 640), Brightness.dark, const Locale('ru'), 1.5),
    (const Size(390, 844), Brightness.light, const Locale('en'), 1.0),
    (const Size(820, 900), Brightness.dark, const Locale('ru'), 1.0),
    (const Size(820, 900), Brightness.light, const Locale('en'), 1.0),
  ]) {
    testWidgets(
      'exact diff supports both modes at ${config.$1.width} ${config.$2.name}',
      (tester) async {
        size(tester, config.$1);
        final d = tester.binding.platformDispatcher;
        d.platformBrightnessTestValue = config.$2;
        d.localesTestValue = [config.$3];
        d.textScaleFactorTestValue = config.$4;
        addTearDown(d.clearPlatformBrightnessTestValue);
        addTearDown(d.clearLocalesTestValue);
        addTearDown(d.clearTextScaleFactorTestValue);
        await openDiff(tester);
        expect(find.text('note_outline@1.0.0#1'), findsOneWidget);
        expect(find.text('note_outline@1.0.0#2'), findsOneWidget);
        expect(
          find.text(
            'a3d4d884d3318716da641b9ef0f62e6fc87b8ea4fb5c922642ec203484cb9dce',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            '5e9e7de43a44e7a6a18317afde20a11406f0e262b9010f0a93b25cc9d14f9c0e',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('Initial synthetic proposal.'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Revised synthetic draft; no review inherited.'),
          findsOneWidget,
        );
        await tap(tester, 'pluginDiffSplit');
        expect(
          find.textContaining('Initial synthetic proposal.'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Revised synthetic draft; no review inherited.'),
          findsOneWidget,
        );
        await tap(tester, 'pluginDiffUnified');
        expect(
          find.textContaining('Initial synthetic proposal.'),
          findsOneWidget,
        );
        await tap(tester, 'pluginDiffSection:document:instructions.md');
        expect(find.text('Только описание, не исполнение.'), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(find.byType(SelectableText), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'comparison protected by existing lock lifecycle and exact route',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester, pin: true);
      await openPlugins(tester);
      await tap(tester, 'pluginVersion:note_outline@1.0.0#2');
      await tap(tester, 'pluginCompareOpen');
      expect(find.byType(PluginRevisionDiffScreen), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(key('authPin'), findsOneWidget);
      expect(find.byType(PluginRevisionDiffScreen), findsNothing);
      expect(find.textContaining('Initial synthetic proposal.'), findsNothing);
    },
  );
  testWidgets('actual change text is selectable by long press', (tester) async {
    size(tester, const Size(390, 844));
    await openDiff(tester);
    final line = find.widgetWithText(
      SelectableText,
      '  "changelog": "Initial synthetic proposal.",',
    );
    expect(line, findsOneWidget);
    await tester.ensureVisible(line);
    await tester.pumpAndSettle();
    await tester.longPress(line);
    await tester.pumpAndSettle();
    final editor = find.descendant(
      of: line,
      matching: find.byType(EditableText),
    );
    expect(editor, findsOneWidget);
    final selection = tester.widget<EditableText>(editor).controller.selection;
    expect(selection.isValid, isTrue);
    expect(selection.isCollapsed, isFalse);
  });
  testWidgets('failed exact side never shows partial comparison', (
    tester,
  ) async {
    final fixture = DemoPluginCatalogRepository();
    final list = (await fixture.page(after: 0, limit: 50)).items;
    await tester.pumpWidget(
      MaterialApp(
        home: PluginRevisionDiffScreen(
          repository: _OneSideRepo(fixture),
          before: list[0],
          after: list[1],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Both exact revisions could not be verified. No comparison is shown.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Initial synthetic proposal.'), findsNothing);
    expect(key('pluginDiffSplit'), findsNothing);
  });
}

class _OneSideRepo implements PluginCatalogRepository {
  _OneSideRepo(this.repo);
  final PluginCatalogRepository repo;
  @override
  Future<PluginPage> page({required int after, required int limit}) =>
      repo.page(after: after, limit: limit);
  @override
  Future<PluginDetail?> detail(PluginSummary expected) async =>
      expected.ref.revision == 1 ? repo.detail(expected) : null;
}
