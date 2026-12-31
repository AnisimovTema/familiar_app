import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/exact_plan/data/demo_exact_plan_factory.dart';
import 'package:familiar/features/exact_plan/domain/exact_plan.dart';
import 'package:familiar/features/exact_plan/domain/exact_plan_lab_ledger.dart';
import 'package:familiar/features/exact_plan/presentation/exact_plan_review_bloc.dart';
import 'package:familiar/features/exact_plan/presentation/exact_plan_review_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

Finder key(String name) => find.byKey(Key(name));
Future<void> tap(WidgetTester tester, String name) async {
  await tester.ensureVisible(key(name));
  await tester.pumpAndSettle();
  await tester.tap(key(name));
  await tester.pumpAndSettle();
}

Future<void> openDemoTools(WidgetTester tester) async {
  if (key('exactPlanDemo').evaluate().isEmpty) {
    await tap(tester, 'chatDemoTools');
  }
}

void size(WidgetTester tester, Size value) {
  tester.view.physicalSize = value;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> enter(WidgetTester tester, {bool pin = false}) async {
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
}

ExactPlanReviewBloc reviewBloc(WidgetTester tester) =>
    tester.element(key('exactPlanStatus')).read<ExactPlanReviewBloc>();
String field(WidgetTester tester, String name) => tester
    .widget<SelectableText>(
      find.descendant(of: key(name), matching: find.byType(SelectableText)),
    )
    .data!;

void main() {
  testWidgets(
    'actual narrow chat entry exact review, unmodified value/digests, explicit approve only local selection',
    (tester) async {
      size(tester, const Size(320, 640));
      await enter(tester);
      await openDemoTools(tester);
      await tap(tester, 'exactPlanDemo');
      expect(find.byType(ExactPlanReviewScreen), findsOneWidget);
      expect(find.text('Personal chat'), findsWidgets);
      final bloc = reviewBloc(tester);
      final review = bloc.state.review;
      expect(field(tester, 'exactPlanOperation'), review.plan.operation);
      expect(field(tester, 'exactPlanTarget'), review.plan.target);
      expect(field(tester, 'exactPlanValue'), review.plan.value);
      expect(field(tester, 'exactPlanDigest'), review.planDigest);
      expect(
        tester.widget<SelectableText>(key('exactPlanCanonical')).data,
        review.canonicalPlanText,
      );
      expect(key('exactPlanDisclosure'), findsOneWidget);
      expect(key('exactPlanNoExecution'), findsOneWidget);
      expect(bloc.state.status, ExactPlanReviewStatus.pending);
      expect(bloc.state.localChoice, isNull);
      await tap(tester, 'exactPlanApprove');
      expect(bloc.state.localChoice!.choice, ExactPlanChoice.approve);
      expect(find.text('Local choice: approve (demo)'), findsOneWidget);
      expect(key('exactPlanApprove'), findsNothing);
      expect(key('exactPlanReject'), findsNothing);
      expect(find.text('Demo: approved'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(key('activeChat:demo-personal'), findsOneWidget);
      // Previous message-only synthetic action remains distinct and usable.
      await tester.tap(key('demoProposal'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      final reject = find.widgetWithText(FamiliarOutlinedButton, 'Reject');
      await tester.ensureVisible(reject);
      await tester.pumpAndSettle();
      await tester.tap(reject);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(find.text('Demo: rejected'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'project review scoped to exact fixture chat, explicit reject and fresh review not inherited',
    (tester) async {
      size(tester, const Size(820, 900));
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.dark;
      addTearDown(
        tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
      );
      await enter(tester);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceToggle:demo-project-library');
      await tap(tester, 'workspaceChat:demo-library-reading');
      await openDemoTools(tester);
      await tap(tester, 'exactPlanDemo');
      final review = reviewBloc(tester).state.review;
      expect(review.plan.chatId, 2);
      expect(find.text('Reading plan'), findsWidgets);
      await tap(tester, 'exactPlanReject');
      expect(find.text('Local choice: reject (demo)'), findsOneWidget);
      expect(
        reviewBloc(tester).state.localChoice!.choice,
        ExactPlanChoice.reject,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceChat:demo-library-review');
      await openDemoTools(tester);
      await tap(tester, 'exactPlanDemo');
      final newReview = reviewBloc(tester).state.review;
      expect(newReview.plan.chatId, 3);
      expect(newReview.challengeId, isNot(review.challengeId));
      expect(reviewBloc(tester).state.localChoice, isNull);
      expect(find.text('Book discussion'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'PIN lock removes review, invalidates pending challenge, sign-out resets session ledger',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester, pin: true);
      await openDemoTools(tester);
      final ledger = tester
          .element(key('exactPlanDemo'))
          .read<ExactPlanLabLedger>();
      await openDemoTools(tester);
      await tap(tester, 'exactPlanDemo');
      final review = reviewBloc(tester).state.review;
      expect(key('exactPlanStatus'), findsOneWidget);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(find.text('Familiar is locked'), findsOneWidget);
      expect(find.byType(ExactPlanReviewScreen), findsNothing);
      expect(key('exactPlanApprove'), findsNothing);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await openDemoTools(tester);
      expect(
        tester.element(key('exactPlanDemo')).read<ExactPlanLabLedger>(),
        same(ledger),
      );
      expect(
        () => ledger.register(
          review,
          nowUnix: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        ),
        throwsA(
          isA<ExactPlanFailure>().having(
            (e) => e.kind,
            'kind',
            ExactPlanFailureKind.replay,
          ),
        ),
      );
      await tap(tester, 'nav:profile');
      await tap(tester, 'authProfileSignOut');
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await openDemoTools(tester);
      expect(
        tester.element(key('exactPlanDemo')).read<ExactPlanLabLedger>(),
        isNot(same(ledger)),
      );
      await openDemoTools(tester);
      await tap(tester, 'exactPlanDemo');
      expect(
        reviewBloc(tester).state.review.challengeId,
        isNot(review.challengeId),
      );
      expect(reviewBloc(tester).state.localChoice, isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'expired/replayed review shows safe terminal state with no choice buttons',
    (tester) async {
      final review = DemoExactPlanFactory(clock: () => 10000)
          .create(fixtureChatId: 7, russian: false);
      size(tester, const Size(390, 844));
      final ledger = ExactPlanLabLedger();
      ledger.register(review, nowUnix: 10000);
      ledger.invalidate(review);
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider(
            create: (_) =>
                ExactPlanReviewBloc(review, ledger, clock: () => 10000),
            child: const ExactPlanReviewScreen(chatLabel: 'Fixture chat'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Review unavailable'), findsOneWidget);
      expect(key('exactPlanApprove'), findsNothing);
      expect(key('exactPlanReject'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      final expiryLedger = ExactPlanLabLedger();
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider(
            create: (_) =>
                ExactPlanReviewBloc(review, expiryLedger, clock: () => 10090),
            child: const ExactPlanReviewScreen(chatLabel: 'Fixture chat'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Review expired'), findsOneWidget);
      expect(key('exactPlanApprove'), findsNothing);
      expect(key('exactPlanReject'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Russian narrow exact value and localized no-authorization notice',
    (tester) async {
      size(tester, const Size(320, 640));
      tester.binding.platformDispatcher.localesTestValue = const [Locale('ru')];
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
      await enter(tester);
      await openDemoTools(tester);
      await tap(tester, 'exactPlanDemo');
      expect(find.text('Точный план · демо'), findsOneWidget);
      expect(field(tester, 'exactPlanValue'), 'Демо: точное значение «пример»');
      await tap(tester, 'exactPlanReject');
      expect(find.text('Локальный выбор: отклонить (демо)'), findsOneWidget);
      expect(key('exactPlanNoExecution'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // Pop route with explicit navigation; avoids any live timer in teardown.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
