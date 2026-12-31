import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:familiar/shared/presentation/familiar_fields.dart';
import 'package:familiar/features/quick_notes/presentation/quick_notes_bloc.dart';
import 'package:familiar/features/quick_notes/presentation/quick_notes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'notes_sync_bloc_test.dart'
    show ControlledNotes, personal, project, create, op;
import 'quick_notes_widget_test.dart' show key, tap, size;

void main() {
  testWidgets(
    'revoked scope hides pending archive confirmation and editor discard overlays',
    (tester) async {
      size(tester, const Size(390, 844));
      final repo = ControlledNotes();
      await repo.delegate.submit(create(project));
      final bloc = QuickNotesBloc(repo);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: bloc,
            child: const QuickNotesScreen(
              scope: project,
              scopeLabel: 'Project',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final note = bloc.state.page(project)!.items.single;
      await tap(tester, 'noteArchive:${note.id}');
      expect(find.text('Archive note?'), findsOneWidget);
      repo.revoke(project);
      await tester.pumpAndSettle();
      expect(find.text('Archive note?'), findsNothing);
      expect(key('notesScopeDenied'), findsOneWidget);
      expect(key('noteItem:${note.id}'), findsNothing);
    },
  );
  testWidgets(
    'revocation while dirty discard dialog open closes editor and hides text',
    (tester) async {
      size(tester, const Size(390, 844));
      final repo = ControlledNotes();
      final bloc = QuickNotesBloc(repo);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: bloc,
            child: const QuickNotesScreen(
              scope: project,
              scopeLabel: 'Project',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'noteCreate');
      await tester.enterText(key('noteBody'), 'Private synthetic unsaved text');
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard unsaved changes?'), findsOneWidget);
      repo.revoke(project);
      await tester.pumpAndSettle();
      expect(find.text('Discard unsaved changes?'), findsNothing);
      expect(find.text('Private synthetic unsaved text'), findsNothing);
      expect(key('noteBody'), findsNothing);
      expect(key('notesScopeDenied'), findsOneWidget);
    },
  );
  testWidgets(
    'unconfirmed write retains exact draft, explicit recovery on list, no second create',
    (tester) async {
      size(tester, const Size(390, 844));
      final repo = ControlledNotes()..loseResponse = true;
      final bloc = QuickNotesBloc(repo, operationId: () => op);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: bloc,
            child: const QuickNotesScreen(
              scope: personal,
              scopeLabel: 'Personal',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'noteCreate');
      await tester.enterText(key('noteBody'), 'Exact pending body\n');
      await tap(tester, 'noteSave');
      expect(key('noteRecover'), findsOneWidget);
      expect(
        find.text('Outcome unconfirmed. Recover the original operation.'),
        findsOneWidget,
      );
      expect(
        tester.widget<FamiliarTextField>(key('noteBody')).controller!.text,
        'Exact pending body\n',
      );
      expect(
        tester.widget<FamiliarTextButton>(key('noteSave')).onPressed,
        isNull,
      );
      await tap(tester, 'noteLeavePending');
      expect(key('notesPending'), findsOneWidget);
      expect(
        tester.widget<FamiliarIconButton>(key('noteCreate')).onPressed,
        isNull,
      );
      await tap(tester, 'notesRecover');
      expect(key('notesPending'), findsNothing);
      expect(find.text('Exact pending body'), findsWidgets);
      expect(repo.requests, hasLength(1));
      expect(repo.recoveries.single, same(repo.requests.single));
    },
  );
  testWidgets(
    'read-only project displays exact text but cannot edit or archive',
    (tester) async {
      size(tester, const Size(390, 844));
      final repo = ControlledNotes()..readOnly.add(project);
      await repo.delegate.submit(create(project));
      final bloc = QuickNotesBloc(repo);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: bloc,
            child: const QuickNotesScreen(
              scope: project,
              scopeLabel: 'Project',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<FamiliarIconButton>(key('noteCreate')).onPressed,
        isNull,
      );
      final note = bloc.state.page(project)!.items.single;
      expect(
        tester
            .widget<FamiliarIconButton>(key('noteArchive:${note.id}'))
            .onPressed,
        isNull,
      );
      await tap(tester, 'noteItem:${note.id}');
      expect(tester.widget<FamiliarTextField>(key('noteBody')).readOnly, true);
      expect(key('noteSave'), findsNothing);
      repo.revoke(project);
      await tester.pumpAndSettle();
      expect(key('noteBody'), findsNothing);
      expect(key('notesScopeDenied'), findsOneWidget);
    },
  );
}
