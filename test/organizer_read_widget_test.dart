import 'package:familiar/features/organizer/presentation/organizer_read_bloc.dart';
import 'package:familiar/features/organizer/presentation/organizer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'organizer_read_bloc_test.dart' show FakeOrganizerRead, personal;
import 'quick_notes_widget_test.dart' show key, tap, size;

void main() {
  testWidgets(
    '320 Russian dark read-only layout stays readable and exposes no assumed assignments',
    (tester) async {
      size(tester, const Size(320, 640));
      tester.binding.platformDispatcher.localesTestValue = const [Locale('ru')];
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.dark;
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
      addTearDown(
        tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
      );
      final repo = FakeOrganizerRead(),
          bloc = OrganizerReadBloc(repo, personal);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      await tester.pumpWidget(
        BlocProvider.value(
          value: bloc,
          child: MaterialApp(
            supportedLocales: const [Locale('ru')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            darkTheme: ThemeData.dark(),
            themeMode: ThemeMode.system,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  key: const Key('readOrganizerEntry'),
                  onPressed: () => openOrganizer(context),
                  child: const Text('Open organizer'),
                ),
              ),
            ),
          ),
        ),
      );
      await tap(tester, 'readOrganizerEntry');
      expect(
        find.text('Изолированный контур Core • только чтение'),
        findsOneWidget,
      );
      expect(find.text('Приоритет'), findsNothing);
      await tap(tester, 'organizerReadDetails:G1');
      expect(find.text('T3 · Child 3 · Запланировано'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'explicit read-only route shows verified groups, no mutation controls, revoke clears nested data',
    (tester) async {
      size(tester, const Size(390, 844));
      final repo = FakeOrganizerRead(),
          bloc = OrganizerReadBloc(repo, personal);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      await tester.pumpWidget(
        BlocProvider.value(
          value: bloc,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  key: const Key('readOrganizerEntry'),
                  onPressed: () => openOrganizer(context),
                  child: const Text('Open organizer'),
                ),
              ),
            ),
          ),
        ),
      );
      await tap(tester, 'readOrganizerEntry');
      expect(key('organizerReadLabel'), findsOneWidget);
      expect(key('organizerReadOnly'), findsOneWidget);
      expect(key('organizerReadAssigneeUnsupported'), findsOneWidget);
      expect(key('organizerCreate'), findsNothing);
      expect(key('organizerReadItem:G1'), findsOneWidget);
      expect(key('organizerReadItem:T24'), findsOneWidget);
      await tap(tester, 'organizerReadDetails:G1');
      expect(find.text('T3 · Child 3 · To do'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('Mark done locally'), findsNothing);
      repo.revoke();
      await tester.pumpAndSettle();
      expect(key('organizerReadError'), findsOneWidget);
      expect(key('organizerReadItem:G1'), findsNothing);
      expect(find.text('T3 · Child 3 · To do'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
