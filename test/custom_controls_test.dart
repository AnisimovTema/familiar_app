import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:familiar/shared/presentation/familiar_fields.dart';
import 'package:familiar/shared/presentation/familiar_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'workspace_widget_test.dart' show size, tap;

void main() {
  testWidgets(
    'owned button: minimum target, pointer and keyboard activation, disabled non-action',
    (tester) async {
      var count = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                FamiliarFilledButton(
                  key: const Key('action'),
                  onPressed: () => count++,
                  child: const Text('Run action'),
                ),
                const FamiliarOutlinedButton(
                  key: Key('disabled'),
                  onPressed: null,
                  child: Text('Disabled'),
                ),
                FamiliarIconButton(
                  key: const Key('icon'),
                  icon: const Icon(Icons.close),
                  tooltip: 'Close',
                  onPressed: () => count++,
                ),
              ],
            ),
          ),
        ),
      );
      final a = find.byKey(const Key('action'));
      expect(find.byType(FilledButton), findsNothing);
      expect(tester.getSize(a).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(a).height, greaterThanOrEqualTo(48));
      await tester.tap(a);
      await tester.pumpAndSettle();
      expect(count, 1);
      await tester.tapAt(tester.getCenter(find.byKey(const Key('disabled'))));
      await tester.pumpAndSettle();
      expect(count, 1);
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Close'), findsOneWidget);
      semantics.dispose();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(count, 2);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'owned form preserves native input connection, limits and validators across focus',
    (tester) async {
      final a = TextEditingController(), b = TextEditingController();
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      final form = GlobalKey<FormState>();
      var valid = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Form(
              key: form,
              child: Column(
                children: [
                  FamiliarFormField(
                    key: const Key('a'),
                    controller: a,
                    decoration: const InputDecoration(labelText: 'Name'),
                    maxLength: 4,
                    validator: (v) =>
                        v == null || v.isEmpty ? 'Name required' : null,
                  ),
                  FamiliarFormField(
                    key: const Key('b'),
                    controller: b,
                    decoration: const InputDecoration(labelText: 'Password'),
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    autocorrect: false,
                    enableSuggestions: false,
                    validator: (v) =>
                        v == null || v.isEmpty ? 'Password required' : null,
                  ),
                  FamiliarFilledButton(
                    key: const Key('save'),
                    onPressed: () => valid = form.currentState!.validate(),
                    child: const Text('Save'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('save')));
      await tester.pumpAndSettle();
      expect(valid, isFalse);
      expect(find.text('Name required'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('a')), 'abcde');
      expect(a.text, 'abcd');
      await tester.enterText(find.byKey(const Key('b')), 'fixture-only');
      expect(b.text, 'fixture-only');
      final field = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const Key('b')),
          matching: find.byType(TextField),
        ),
      );
      expect(field.decoration, isNull);
      expect(field.obscureText, isTrue);
      expect(field.autofillHints, contains(AutofillHints.password));
      expect(field.autocorrect, isFalse);
      expect(field.enableSuggestions, isFalse);
      await tester.tap(find.byKey(const Key('save')));
      await tester.pumpAndSettle();
      expect(valid, isTrue);
      expect(find.text('Name required'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('owned select dialog, choice and cancellation', (tester) async {
    String current = 'a';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, set) => FamiliarSelectField<String>(
              key: const Key('choice'),
              initialValue: current,
              items: const [
                FamiliarOption(value: 'a', child: Text('Alpha')),
                FamiliarOption(value: 'b', child: Text('Beta')),
              ],
              decoration: const InputDecoration(labelText: 'Choose'),
              onChanged: (v) => set(() => current = v!),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('choice')));
    await tester.pumpAndSettle();
    expect(find.byType(FamiliarDialog), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.text('Beta').last);
    await tester.pumpAndSettle();
    expect(current, 'b');
    await tester.tap(find.byKey(const Key('choice')));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(current, 'b');
    expect(find.byType(FamiliarDialog), findsNothing);
  });
  testWidgets(
    'owned switch checkbox chip update only after direct user action',
    (tester) async {
      bool s = false, c = false, f = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, set) => Column(
                children: [
                  FamiliarSwitchTile(
                    key: const Key('switch'),
                    title: const Text('Use setting'),
                    value: s,
                    onChanged: (v) => set(() => s = v),
                  ),
                  FamiliarCheckboxTile(
                    key: const Key('check'),
                    title: const Text('Complete'),
                    value: c,
                    onChanged: (v) => set(() => c = v!),
                  ),
                  FamiliarFilterChip(
                    key: const Key('filter'),
                    label: const Text('Filter'),
                    selected: f,
                    onSelected: (v) => set(() => f = v),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(s || c || f, isFalse);
      await tester.tap(find.byKey(const Key('switch')));
      await tester.pumpAndSettle();
      expect(s, isTrue);
      await tester.tap(find.byKey(const Key('check')));
      await tester.pumpAndSettle();
      expect(c, isTrue);
      await tester.tap(find.byKey(const Key('filter')));
      await tester.pumpAndSettle();
      expect(f, isTrue);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(find.byType(FilterChip), findsNothing);
    },
  );
  testWidgets('owned progress can render static under reduced motion', (
    tester,
  ) async {
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(
          disableAnimations: true,
          reduceMotion: true,
        );
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              FamiliarLinearProgress(value: .5, semanticsLabel: 'Progress'),
              FamiliarLinearProgress(),
              FamiliarCircularProgress(),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'compact Russian shell at 150% has no overflow or clipping errors',
    (tester) async {
      size(tester, const Size(320, 640));
      final d = tester.binding.platformDispatcher;
      d.textScaleFactorTestValue = 1.5;
      d.localesTestValue = const [Locale('ru')];
      addTearDown(d.clearTextScaleFactorTestValue);
      addTearDown(d.clearLocalesTestValue);
      await tester.pumpWidget(FamiliarApp(repository: DemoChatRepository()));
      await tester.pumpAndSettle();
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      for (final id in ['home', 'profile', 'chat']) {
        await tap(tester, 'nav:$id');
        expect(tester.takeException(), isNull, reason: id);
      }
    },
  );
}
