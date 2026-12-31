import 'package:familiar/shared/presentation/familiar_fields.dart';
import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/development/data/demo_development_repository.dart';
import 'package:familiar/features/development/domain/development.dart';
import 'package:familiar/features/development/presentation/development_bloc.dart';
import 'package:familiar/features/development/presentation/skill_screen.dart';
import 'package:familiar/features/development/presentation/skill_syntax_controller.dart';
import 'package:familiar/features/development/presentation/training_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

Finder key(String name) => find.byKey(Key(name));
Future<void> tap(WidgetTester tester, String name) async {
  // The custom editor's native caret can schedule a final reveal after input.
  // Wait for that layout/scroll before scrolling the requested control into view.
  await tester.pumpAndSettle();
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

Future<void> demo(
  WidgetTester tester, {
  bool pin = false,
  bool training = false,
}) async {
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
  expect(tester.widget<FamiliarTile>(key('memorySkillsTile')).enabled, isTrue);
  expect(
    tester.widget<FamiliarTile>(key('memoryTrainingTile')).enabled,
    isTrue,
  );
  expect(find.textContaining('5 skills · 1 for review'), findsOneWidget);
  expect(find.textContaining('1 in progress · 1 for review'), findsOneWidget);
  await tap(tester, training ? 'memoryTrainingTile' : 'memorySkillsTile');
}

Future<DevelopmentBloc> standalone(
  WidgetTester tester,
  Widget screen, {
  bool dark = false,
}) async {
  final bloc = DevelopmentBloc(DemoDevelopmentRepository())
    ..add(const DevelopmentStarted());
  addTearDown(bloc.close);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
      home: BlocProvider.value(value: bloc, child: screen),
    ),
  );
  await tester.pumpAndSettle();
  return bloc;
}

void main() {
  testWidgets(
    '320px skill filters and actual syntax controller retain exact text/selection/composition',
    (tester) async {
      size(tester, const Size(320, 640));
      final bloc = await standalone(tester, const SkillsScreen());
      await tap(tester, 'skillFilter:review');
      expect(bloc.state.visibleSkills.single.status, SkillStatus.review);
      expect(key('skillItem:demo-skill-3'), findsOneWidget);
      expect(key('skillItem:demo-skill-4'), findsNothing);
      final controller = SkillSyntaxController(
        text: '# Heading\nkey: value\n```dart\nconst x = 1;\n```\n',
      );
      addTearDown(controller.dispose);
      final context = tester.element(key('skillItem:demo-skill-3'));
      controller.selection = const TextSelection(
        baseOffset: 2,
        extentOffset: 5,
      );
      final span = controller.buildTextSpan(
        context: context,
        style: const TextStyle(fontFamily: 'monospace'),
        withComposing: false,
      );
      expect(span.toPlainText(), controller.text);
      expect(
        span.children!.whereType<TextSpan>().any(
          (part) => part.style?.color != null,
        ),
        isTrue,
      );
      expect(
        controller.selection,
        const TextSelection(baseOffset: 2, extentOffset: 5),
      );
      controller.value = controller.value.copyWith(
        composing: const TextRange(start: 2, end: 5),
      );
      expect(
        controller
            .buildTextSpan(
              context: context,
              style: const TextStyle(),
              withComposing: true,
            )
            .toPlainText(),
        controller.text,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tablet dark catalog short tiles in two columns and archive filter',
    (tester) async {
      size(tester, const Size(820, 900));
      final bloc = await standalone(tester, const SkillsScreen(), dark: true);
      final first = key('skillItem:demo-skill-1'),
          second = key('skillItem:demo-skill-2');
      await tester.ensureVisible(first);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(first).dy, tester.getTopLeft(second).dy);
      expect(
        tester.getTopLeft(first).dx,
        lessThan(tester.getTopLeft(second).dx),
      );
      await tap(tester, 'skillArchivedFilter');
      expect(bloc.state.visibleSkills, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'actual profile skill import, exact-version review, new draft, historical export and local clipboard',
    (tester) async {
      size(tester, const Size(390, 844));
      await demo(tester);
      await tap(tester, 'skillImport');
      await tap(tester, 'skillFixtureImport');
      final fixture = DemoDevelopmentRepository.fixtureText();
      expect(
        tester
            .widget<FamiliarFormField>(key('skillInstruction'))
            .controller!
            .text,
        fixture,
      );
      await tester.enterText(key('skillTitle'), 'Local skill');
      await tap(tester, 'skillAuthor');
      await tester.tap(find.text('Assistessa').last);
      await tester.pumpAndSettle();
      await tap(tester, 'skillSave');
      await tap(tester, 'skillItem:local-skill-1');
      expect(find.text('Author: Assistessa'), findsOneWidget);
      await tap(tester, 'skillSubmitReview');
      await tap(tester, 'skillApprove');
      expect(find.byType(FamiliarDialog), findsOneWidget);
      await tap(tester, 'skillReviewCancel');
      expect(key('skillApprove'), findsOneWidget);
      await tap(tester, 'skillApprove');
      await tap(tester, 'skillReviewConfirm');
      expect(find.text('Approved locally · v1'), findsOneWidget);
      await tap(tester, 'skillEdit');
      expect(
        tester.widget<FamiliarFormField>(key('skillInstruction')).controller,
        isA<SkillSyntaxController>(),
      );
      const revised = '# New draft\ntools: none\n';
      await tester.enterText(key('skillInstruction'), revised);
      await tap(tester, 'skillAuthor');
      await tester.tap(find.text('Eva').last);
      await tester.pumpAndSettle();
      await tap(tester, 'skillSave');
      expect(find.text('Learning · v2'), findsOneWidget);
      expect(find.text('Author: Assistessa'), findsOneWidget);
      expect(find.text('Version author: Eva'), findsOneWidget);
      expect(key('skillApprove'), findsNothing);
      await tap(tester, 'skillVersion:local-skill-1-v1');
      expect(find.text('Reviewer: Owner (demo)'), findsOneWidget);
      await tap(tester, 'skillVersionExport');
      expect(
        tester.widget<SelectableText>(key('skillExportText')).data,
        fixture,
      );
      String? copied;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tap(tester, 'skillCopyText');
      expect(copied, fixture);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'training plan separate, pause/resume, check required, linked skill remains unapproved',
    (tester) async {
      size(tester, const Size(390, 844));
      await demo(tester, training: true);
      await tap(tester, 'trainingCreate');
      await tester.enterText(key('trainingTitle'), 'Local learning');
      await tester.enterText(key('trainingObjective'), 'Learn demo');
      await tap(tester, 'trainingResultSkill');
      await tester.tap(find.text('Example outline').last);
      await tester.pumpAndSettle();
      await tap(tester, 'trainingSave');
      await tap(tester, 'trainingItem:local-training-1');
      await tap(tester, 'trainingStart');
      await tap(tester, 'trainingPause');
      expect(tester.widget<Text>(key('trainingCurrentStatus')).data, 'Paused');
      await tap(tester, 'trainingResume');
      await tap(tester, 'trainingSubmit');
      expect(
        find.textContaining('Local demo change could not be completed'),
        findsOneWidget,
      );
      expect(
        tester.widget<Text>(key('trainingCurrentStatus')).data,
        'In progress',
      );
      await tap(tester, 'trainingEdit');
      await tester.enterText(key('trainingPractice'), 'Synthetic practice');
      await tester.enterText(key('trainingCheck'), 'Synthetic check');
      await tester.enterText(key('trainingResults'), 'Synthetic result');
      await tap(tester, 'trainingSave');
      await tap(tester, 'trainingSubmit');
      await tap(tester, 'trainingReturn');
      await tap(tester, 'trainingSubmit');
      await tap(tester, 'trainingComplete');
      expect(
        tester.widget<Text>(key('trainingCurrentStatus')).data,
        'Completed',
      );
      expect(find.textContaining('Completed locally'), findsOneWidget);
      await tap(tester, 'trainingLinkedSkill');
      expect(find.text('Planned · v1'), findsOneWidget);
      expect(key('skillApprove'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PIN background closes exact-version review dialog, retains pending draft then sign-out clears',
    (tester) async {
      size(tester, const Size(390, 844));
      await demo(tester, pin: true);
      await tap(tester, 'skillImport');
      await tap(tester, 'skillFixtureImport');
      await tester.enterText(key('skillTitle'), 'Session skill');
      await tap(tester, 'skillSave');
      await tap(tester, 'skillItem:local-skill-1');
      await tap(tester, 'skillSubmitReview');
      await tap(tester, 'skillApprove');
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
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileMemory');
      await tap(tester, 'memorySkillsTile');
      await tap(tester, 'skillItem:local-skill-1');
      expect(find.text('Review · v1'), findsOneWidget);
      expect(key('skillApprove'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'authProfileSignOut');
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileMemory');
      await tap(tester, 'memorySkillsTile');
      expect(find.text('Session skill'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('training tablet status counts separate from skills', (
    tester,
  ) async {
    size(tester, const Size(820, 900));
    final bloc = await standalone(tester, const TrainingScreen(), dark: true);
    await tap(tester, 'trainingFilter:paused');
    expect(bloc.state.visibleTraining.single.status, TrainingStatus.paused);
    expect(key('trainingItem:demo-training-3'), findsOneWidget);
    expect(key('trainingItem:demo-training-1'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'reject exact local review, archive and restore remain disabled; other author label validated',
    (tester) async {
      size(tester, const Size(390, 844));
      await demo(tester);
      await tap(tester, 'skillImport');
      await tap(tester, 'skillFixtureImport');
      await tap(tester, 'skillAuthor');
      await tester.tap(find.text('Other').last);
      await tester.pumpAndSettle();
      await tap(tester, 'skillSave');
      expect(find.text('Enter an author label'), findsOneWidget);
      await tester.enterText(key('skillOtherAuthor'), 'Synthetic author');
      await tap(tester, 'skillSave');
      await tap(tester, 'skillItem:local-skill-1');
      expect(find.text('Author: Synthetic author'), findsOneWidget);
      await tap(tester, 'skillSubmitReview');
      await tap(tester, 'skillReject');
      await tap(tester, 'skillReviewConfirm');
      expect(
        find.text('Current version: v1 · Rejected locally'),
        findsOneWidget,
      );
      expect(key('skillSubmitReview'), findsNothing);
      await tap(tester, 'skillDisable');
      await tap(tester, 'skillArchive');
      expect(find.text('Archived locally'), findsOneWidget);
      expect(
        tester.widget<FamiliarIconButton>(key('skillEdit')).onPressed,
        isNull,
      );
      await tap(tester, 'skillRestore');
      expect(find.text('Disabled · v1'), findsOneWidget);
      expect(key('skillApprove'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Russian narrow development catalog labels and synthetic status counts',
    (tester) async {
      size(tester, const Size(320, 640));
      final bloc = DevelopmentBloc(DemoDevelopmentRepository(russian: true))
        ..add(const DevelopmentStarted());
      addTearDown(bloc.close);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: BlocProvider.value(value: bloc, child: const SkillsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Скиллы'), findsOneWidget);
      await tap(tester, 'skillFilter:review');
      expect(bloc.state.visibleSkills.single.status, SkillStatus.review);
      expect(find.textContaining('На проверке'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
