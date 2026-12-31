import 'package:familiar/features/organizer/domain/organizer_read.dart';
import 'package:familiar/features/organizer/presentation/organizer_read_bloc.dart';
import 'package:familiar/features/organizer/presentation/organizer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'organizer_ownership_bloc_test.dart' show OwnershipFixture, personal;
import 'quick_notes_widget_test.dart' show key, tap, size;

void main() {
  testWidgets(
    'explicit personal task, assignment and unknown groups; owner filter and no adopt/edit action',
    (tester) async {
      size(tester, const Size(390, 844));
      final repo = OwnershipFixture(), bloc = OrganizerReadBloc(repo, personal);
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
      expect(key('organizerReadOwnership'), findsOneWidget);
      expect(key('organizerReadProjectsUnsupported'), findsOneWidget);
      expect(key('organizerReadGoalOwnerGroup:assistant'), findsOneWidget);
      expect(
        find.textContaining('Assistessa goal assignments'),
        findsOneWidget,
      );
      for (final owner in OrganizerReadOwner.values) {
        expect(key('organizerReadOwnerGroup:${owner.name}'), findsOneWidget);
      }
      expect(key('organizerReadOwner:T3'), findsOneWidget);
      expect(key('organizerReadOwner:T2'), findsOneWidget);
      expect(key('organizerReadProvenance:T1'), findsOneWidget);
      expect(find.text('Legacy record · unclassified'), findsOneWidget);
      expect(key('organizerCreate'), findsNothing);
      expect(find.text('Adopt'), findsNothing);
      await tap(tester, 'organizerReadOwnerFilter:task:assistant');
      expect(key('organizerReadItem:T3'), findsNothing);
      expect(key('organizerReadItem:T1'), findsNothing);
      expect(key('organizerReadItem:T2'), findsOneWidget);
      await tap(tester, 'organizerReadDetails:G1');
      expect(find.textContaining('T3 · Fixture user task'), findsOneWidget);
      expect(
        find.textContaining('T2 · Fixture assistant task'),
        findsOneWidget,
      );
      expect(find.textContaining('T1 · Fixture unknown task'), findsOneWidget);
      repo.revoke();
      await tester.pumpAndSettle();
      expect(key('organizerReadError'), findsOneWidget);
      expect(key('organizerReadItem:T2'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
