import 'package:familiar/features/files/data/demo_file_repository.dart';
import 'package:familiar/features/files/domain/files.dart';
import 'package:familiar/features/files/presentation/files_bloc.dart';
import 'package:familiar/shared/presentation/familiar_fields.dart';
import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'files_widget_test.dart' show back, openFiles;
import 'quick_notes_widget_test.dart' show enter, key, size, tap;

class _WrongPathRepository extends DemoFileRepository {
  _WrongPathRepository() : super(projectIds: const []);
  @override
  FilePage list(
    FileScope scope, {
    String? folderId,
    String query = '',
    bool searchAllFolders = false,
    int limit = 20,
    FileSort sort = FileSort.nameAscending,
    FileGroup group = FileGroup.none,
  }) {
    final page = super.list(
      scope,
      folderId: folderId,
      query: query,
      searchAllFolders: searchAllFolders,
      limit: limit,
      sort: sort,
      group: group,
    );
    if (!searchAllFolders || page.items.isEmpty) return page;
    final wrong = read(const FileScope.assistant(), 'assistant:docs');
    return FilePage(
      page.items,
      page.total,
      folderTrails: {
        ...page.folderTrails,
        page.items.first.id: [wrong],
      },
    );
  }
}

void main() {
  test('explicit nonempty scope search remains same-scope, exact paths, sorted/grouped before page', () async {
    final bloc = FilesBloc(DemoFileRepository(projectIds: ['a', 'b']));
    addTearDown(bloc.close);
    const personal = FileScope.personal();
    expect(bloc.list(personal, query: 'example').items, isEmpty);
    final found = bloc.list(personal, query: 'example', searchAllFolders: true);
    expect(found.total, 3);
    expect(found.items.map((f) => f.id).toSet(), {
      'user:code',
      'user:text',
      'user:video',
    });
    expect(found.folderTrails['user:code']!.single.id, 'user:docs');
    expect(found.folderTrails['user:video']!.single.id, 'user:media');
    final project = bloc.list(
      const FileScope.project('a'),
      query: 'example',
      searchAllFolders: true,
    );
    expect(
      project.items.every((f) => f.scope == const FileScope.project('a')),
      true,
    );
    expect(
      project.folderTrails.values
          .expand((x) => x)
          .every((f) => f.scope == const FileScope.project('a')),
      true,
    );
    final all = bloc.list(
      personal,
      query: 'sample',
      searchAllFolders: true,
      sort: FileSort.nameDescending,
      group: FileGroup.extension,
      limit: 20,
    );
    expect(all.total, 23);
    expect(all.items.first.id, 'user:sample23');
    expect(all.items.length, 20);
    expect(bloc.list(personal, query: '', searchAllFolders: false).total, 26);
    expect(
      () => bloc.list(personal, query: '  ', searchAllFolders: true),
      throwsA(isA<FilesException>()),
    );
    expect(
      () => bloc.list(
        personal,
        folderId: 'assistant:docs',
        query: 'example',
        searchAllFolders: true,
      ),
      throwsA(isA<FilesException>()),
    );
    expect(
      () => bloc.list(
        const FileScope.project('unknown'),
        query: 'example',
        searchAllFolders: true,
      ),
      throwsA(isA<FilesException>()),
    );
    expect(bloc.state, 0);
    expect(
      () => const UnavailableFileRepository().list(
        personal,
        query: 'example',
        searchAllFolders: true,
      ),
      throwsA(isA<FilesException>()),
    );
  });

  test('a malformed cross-scope ancestor cannot be presented', () async {
    final bloc = FilesBloc(_WrongPathRepository());
    addTearDown(bloc.close);
    expect(
      () => bloc.list(
        const FileScope.personal(),
        query: 'dart',
        searchAllFolders: true,
      ),
      throwsA(isA<FilesException>()),
    );
  });

  testWidgets(
    'actual profile search nested file with contained path, clear and switch reset scope',
    (t) async {
      size(t, const Size(390, 844));
      await enter(t);
      await openFiles(t);
      await t.enterText(key('filesSearch'), 'dart');
      await t.pumpAndSettle();
      expect(find.text('No matching entries'), findsOneWidget);
      expect(key('fileRow:user:code'), findsNothing);
      await tap(t, 'filesSearchScope');
      expect(key('fileRow:user:code'), findsOneWidget);
      expect(find.textContaining('User uploads › Documents'), findsOneWidget);
      expect(key('fileRow:assistant:code'), findsNothing);
      await tap(t, 'fileRow:user:code');
      expect(key('fileBody'), findsOneWidget);
      await back(t);
      await tap(t, 'filesClearSearch');
      expect(
        t.widget<FamiliarTextField>(key('filesSearch')).controller!.text,
        isEmpty,
      );
      expect(key('filesSearchScope'), findsNothing);
      expect(find.text('20 of 26 entries'), findsOneWidget);

      await tap(t, 'fileRow:user:docs');
      await t.enterText(key('filesSearch'), 'media');
      await t.pumpAndSettle();
      expect(key('fileRow:user:media'), findsNothing);
      await tap(t, 'filesSearchScope');
      await tap(t, 'fileRow:user:media');
      expect(find.text('Media'), findsOneWidget);
      expect(find.text('Documents'), findsNothing);
      expect(key('fileRow:user:photo'), findsOneWidget);
      expect(
        t.widget<FamiliarTextField>(key('filesSearch')).controller!.text,
        isEmpty,
      );
      await t.enterText(key('filesSearch'), 'dart');
      await t.pumpAndSettle();
      await tap(t, 'filesSearchScope');
      final oldTap = t.widget<FamiliarTile>(key('fileRow:user:code')).onTap!;
      await tap(t, 'filesAssistant');
      oldTap();
      await t.pumpAndSettle();
      expect(key('fileBody'), findsNothing);
      expect(
        t.widget<FamiliarTextField>(key('filesSearch')).controller!.text,
        isEmpty,
      );
      expect(key('filesSearchScope'), findsNothing);
      expect(key('fileRow:user:code'), findsNothing);
      expect(key('fileRow:assistant:welcome'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'stale row and actions cannot reopen after exact scope/query ABA',
    (t) async {
      size(t, const Size(390, 844));
      await enter(t);
      await openFiles(t);
      await t.enterText(key('filesSearch'), 'dart');
      await t.pumpAndSettle();
      await tap(t, 'filesSearchScope');
      final oldTap = t.widget<FamiliarTile>(key('fileRow:user:code')).onTap!;
      await tap(t, 'filesAssistant');
      await tap(t, 'filesPersonal');
      await t.enterText(key('filesSearch'), 'dart');
      await t.pumpAndSettle();
      await tap(t, 'filesSearchScope');
      expect(key('fileRow:user:code'), findsOneWidget);
      oldTap();
      await t.pumpAndSettle();
      expect(key('fileBody'), findsNothing);
      expect(t.takeException(), isNull);
      await tap(t, 'fileRow:user:code');
      expect(key('fileBody'), findsOneWidget);
      await back(t);
      await tap(t, 'filesAssistant');
      await t.enterText(key('filesSearch'), 'dart');
      await t.pumpAndSettle();
      await tap(t, 'filesSearchScope');
      final oldAction = t
          .widget<FamiliarIconButton>(key('fileActions:assistant:code'))
          .onPressed!;
      await tap(t, 'filesPersonal');
      await tap(t, 'filesAssistant');
      await t.enterText(key('filesSearch'), 'dart');
      await t.pumpAndSettle();
      await tap(t, 'filesSearchScope');
      oldAction();
      await t.pumpAndSettle();
      expect(key('fileOperation:copy'), findsNothing);
      expect(t.takeException(), isNull);
      await tap(t, 'fileActions:assistant:code');
      expect(key('fileOperation:copy'), findsOneWidget);
    },
  );

  testWidgets(
    'project scope search accessible at 320 RU 150% and no other project results',
    (t) async {
      size(t, const Size(320, 640));
      final platform = t.binding.platformDispatcher;
      platform.localesTestValue = [const Locale('ru')];
      platform.textScaleFactorTestValue = 1.5;
      platform.platformBrightnessTestValue = Brightness.dark;
      addTearDown(platform.clearLocalesTestValue);
      addTearDown(platform.clearTextScaleFactorTestValue);
      addTearDown(platform.clearPlatformBrightnessTestValue);
      await enter(t);
      await tap(t, 'workspaceOpen');
      await tap(t, 'workspaceProject:demo-project-library');
      await tap(t, 'projectOpenFiles');
      expect(key('filesAssistant'), findsNothing);
      await t.enterText(key('filesSearch'), 'dart');
      await t.pumpAndSettle();
      await tap(t, 'filesSearchScope');
      expect(key('fileRow:demo-project-library:code'), findsOneWidget);
      expect(key('fileRow:demo-project-studio:code'), findsNothing);
      expect(key('fileRow:user:code'), findsNothing);
      await tap(t, 'fileRow:demo-project-library:code');
      expect(key('fileViewerScope'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
