import 'package:familiar/shared/presentation/familiar_icon.dart';

import '../../../shared/presentation/familiar_fields.dart';
import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_editorial.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';

import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../../../shared/presentation/syntax_editing_controller.dart';
import '../../auth/presentation/auth_bloc.dart';
import '../domain/files.dart';
import 'files_bloc.dart';
import 'files_navigation.dart';
import 'file_management_screen.dart';
import 'file_exchange_screen.dart';

export 'files_navigation.dart' show fileText, pushFilesRoute;

void openFiles(
  BuildContext context, {
  FileScope? project,
  String? projectLabel,
}) => pushFilesRoute(
  context,
  context.read<FilesBloc>(),
  context.read<AuthBloc?>(),
  FileBrowser(project: project, projectLabel: projectLabel),
);

class FileBrowser extends StatefulWidget {
  const FileBrowser({this.project, this.projectLabel, super.key});
  final FileScope? project;
  final String? projectLabel;
  @override
  State<FileBrowser> createState() => _FileBrowserState();
}

class _FileBrowserState extends State<FileBrowser> {
  late FileScope _scope = widget.project ?? const FileScope.personal();
  final _folders = <DemoFile>[];
  final _search = TextEditingController();
  int _limit = 20;
  int _viewEpoch = 0;

  void _updateView(VoidCallback update) {
    if (!mounted) return;
    setState(() {
      _viewEpoch++;
      update();
    });
  }

  bool _searchAllFolders = false;
  FileSort _sort = FileSort.nameAscending;
  FileGroup _group = FileGroup.none;
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _navigate({
    FileScope? scope,
    int? depth,
    DemoFile? folder,
    List<DemoFile>? trail,
  }) {
    if (!mounted) return;
    if (trail != null) {
      // Only a current whole-scope result can replace the breadcrumb.
      if (!_searchAllFolders || folder == null || folder.scope != _scope) {
        return;
      }
      final bloc = context.read<FilesBloc>();
      String? parent;
      try {
        for (final entry in [...trail, folder]) {
          final current = bloc.read(_scope, entry.id);
          if (current.kind != FileKind.folder ||
              current.scope != _scope ||
              current.parentId != parent ||
              current.revision != entry.revision) {
            return;
          }
          parent = current.id;
        }
      } on FilesException {
        return;
      }
    }
    HapticFeedback.selectionClick();
    _updateView(() {
      if (scope != null && widget.project == null) {
        _scope = scope;
        _folders.clear();
      }
      if (depth != null) _folders.removeRange(depth, _folders.length);
      if (trail != null) {
        _folders
          ..clear()
          ..addAll(trail);
      }
      if (folder != null &&
          folder.scope == _scope &&
          folder.kind == FileKind.folder) {
        _folders.add(folder);
      }
      _search.clear();
      _searchAllFolders = false;
      _limit = 20;
    });
  }

  String _scopeLabel(BuildContext context) => switch (_scope.origin) {
    FileOrigin.personal => fileText(
      context,
      'User uploads',
      'Загрузки пользователя',
    ),
    FileOrigin.assistant => fileText(
      context,
      'Assistessa files',
      'Файлы Ассистессы',
    ),
    FileOrigin.project =>
      widget.projectLabel ??
          fileText(context, 'Project files', 'Файлы проекта'),
  };

  @override
  Widget build(BuildContext context) => BlocBuilder<FilesBloc, int>(
    builder: (context, _) {
      final bloc = context.read<FilesBloc>();
      final scope = _scope;
      final folderId = _folders.lastOrNull?.id;
      final query = _search.text;
      final searchAllFolders = _searchAllFolders;
      final viewRevision = bloc.state;
      // Each list publication retires callbacks from the previous view, even
      // when the same scope/query is revisited (ABA).
      final viewEpoch = ++_viewEpoch;
      bool isCurrent() =>
          mounted &&
          _viewEpoch == viewEpoch &&
          context.mounted &&
          identical(context.read<FilesBloc>(), bloc) &&
          !bloc.isClosed &&
          bloc.state == viewRevision &&
          _scope == scope &&
          _folders.lastOrNull?.id == folderId &&
          _search.text == query &&
          _searchAllFolders == searchAllFolders;
      FilePage? page;
      try {
        page = bloc.list(
          scope,
          folderId: folderId,
          query: query,
          searchAllFolders: searchAllFolders,
          limit: _limit,
          sort: _sort,
          group: _group,
        );
      } on FilesException {
        // Never substitute another scope on failure.
      }
      final manageable = bloc.canManage(_scope);
      return GlassFeaturePage(
        title: fileText(context, 'Files', 'Файлы'),
        editorialHeader: true,
        maxContentWidth: 680,
        children: [
          Text(
            fileText(
              context,
              'Local demo • no actual files or uploads',
              'Локальное демо • без реальных файлов и загрузок',
            ),
            key: const Key('filesDemo'),
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: 8),
          FamiliarTile(
            key: const Key('filesExchange'),
            contentPadding: EdgeInsets.zero,
            leading: const FamiliarIcon(FamiliarGlyph.folderOutlined),
            title: Text(fileText(context, 'File exchange', 'Обмен файлами')),
            subtitle: Text(
              fileText(
                context,
                bloc.enableDemoManagement
                    ? 'Not connected · in-memory preview'
                    : 'Not connected',
                bloc.enableDemoManagement
                    ? 'Нет подключения · демо в памяти'
                    : 'Нет подключения',
              ),
            ),
            trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
            onTap: () => pushFilesRoute(
              context,
              bloc,
              context.read<AuthBloc?>(),
              FileExchangeScreen(
                scopeLabel: _scopeLabel(context),
                allowDemo: bloc.enableDemoManagement,
              ),
            ),
          ),
          const FamiliarEditorialDivider(),
          if (widget.project == null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FamiliarChoiceChip(
                  key: const Key('filesPersonal'),
                  label: Text(fileText(context, 'My uploads', 'Мои загрузки')),
                  selected: _scope.origin == FileOrigin.personal,
                  onSelected: (_) =>
                      _navigate(scope: const FileScope.personal()),
                ),
                FamiliarChoiceChip(
                  key: const Key('filesAssistant'),
                  label: Text(fileText(context, 'Assistessa', 'Ассистесса')),
                  selected: _scope.origin == FileOrigin.assistant,
                  onSelected: (_) =>
                      _navigate(scope: const FileScope.assistant()),
                ),
              ],
            ),
          ],
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FamiliarTextButton(
                key: const Key('filesRoot'),
                onPressed: () => _navigate(depth: 0),
                child: Text(_scopeLabel(context)),
              ),
              for (var index = 0; index < _folders.length; index++) ...[
                const FamiliarIcon(FamiliarGlyph.chevronRight, size: 16),
                FamiliarTextButton(
                  key: Key('filesCrumb:$index'),
                  onPressed: () => _navigate(depth: index + 1),
                  child: Text(_folders[index].name),
                ),
              ],
            ],
          ),
          FamiliarTextField(
            key: const Key('filesSearch'),
            controller: _search,
            maxLength: 120,
            onChanged: (value) => _updateView(() {
              if (value.trim().isEmpty) _searchAllFolders = false;
              _limit = 20;
            }),
            decoration: InputDecoration(
              prefixIcon: const FamiliarIcon(FamiliarGlyph.search),
              counterText: '',
              hintText: _searchAllFolders
                  ? fileText(
                      context,
                      'Search this scope',
                      'Поиск в этой области',
                    )
                  : fileText(
                      context,
                      'Search this folder',
                      'Поиск в этой папке',
                    ),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : FamiliarIconButton(
                      key: const Key('filesClearSearch'),
                      icon: const FamiliarIcon(FamiliarGlyph.clear),
                      tooltip: fileText(
                        context,
                        'Clear search',
                        'Очистить поиск',
                      ),
                      onPressed: () => _updateView(() {
                        _search.clear();
                        _searchAllFolders = false;
                        _limit = 20;
                      }),
                    ),
            ),
          ),
          if (_search.text.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FamiliarChoiceChip(
                  key: const Key('filesSearchFolder'),
                  label: Text(fileText(context, 'This folder', 'Эта папка')),
                  selected: !_searchAllFolders,
                  onSelected: (_) => _updateView(() {
                    _searchAllFolders = false;
                    _limit = 20;
                  }),
                ),
                FamiliarChoiceChip(
                  key: const Key('filesSearchScope'),
                  label: Text(
                    fileText(
                      context,
                      'All folders in this scope',
                      'Все папки этой области',
                    ),
                  ),
                  selected: _searchAllFolders,
                  onSelected: (_) => _updateView(() {
                    _searchAllFolders = true;
                    _limit = 20;
                  }),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FamiliarTextButton.icon(
                key: const Key('filesViewOptions'),
                icon: const FamiliarIcon(FamiliarGlyph.tune, size: 18),
                label: Text(
                  fileText(context, 'Sort / group', 'Сортировка / группы'),
                ),
                onPressed: () async {
                  final result =
                      await showModalBottomSheet<(FileSort, FileGroup)>(
                        context: context,
                        useSafeArea: true,
                        isScrollControlled: true,
                        builder: (_) =>
                            _FileViewOptions(sort: _sort, group: _group),
                      );
                  if (!mounted || result == null) return;
                  _updateView(() {
                    _sort = result.$1;
                    _group = result.$2;
                    _limit = 20;
                  });
                },
              ),
              if (manageable)
                FamiliarTextButton.icon(
                  key: const Key('filesTrash'),
                  icon: const FamiliarIcon(
                    FamiliarGlyph.deleteOutline,
                    size: 18,
                  ),
                  label: Text(fileText(context, 'Demo trash', 'Демо-корзина')),
                  onPressed: () => pushFilesRoute(
                    context,
                    bloc,
                    context.read<AuthBloc?>(),
                    FileTrashScreen(
                      scope: _scope,
                      scopeLabel: _scopeLabel(context),
                    ),
                  ),
                ),
            ],
          ),
          Text(
            '${fileSortLabel(context, _sort)} · ${fileGroupLabel(context, _group)}',
            key: const Key('filesViewSelection'),
            style: FamiliarEditorialType.meta(context),
          ),
          if (_scope.origin == FileOrigin.personal)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                fileText(
                  context,
                  'Upload originals are protected from move and trash.',
                  'Исходные загрузки защищены от перемещения и корзины.',
                ),
                style: FamiliarEditorialType.secondary(context),
              ),
            ),
          const SizedBox(height: 8),
          if (page == null)
            Text(
              fileText(
                context,
                'This file scope is unavailable.',
                'Эта область файлов недоступна.',
              ),
              key: const Key('filesUnavailable'),
            )
          else ...[
            Text(
              fileText(
                context,
                '${page.items.length} of ${page.total} entries',
                '${page.items.length} из ${page.total} записей',
              ),
              key: const Key('filesCount'),
            ),
            if (page.items.isEmpty)
              Text(
                fileText(
                  context,
                  'No matching entries',
                  'Нет подходящих записей',
                ),
              ),
            for (var index = 0; index < page.items.length; index++) ...[
              if (_group != FileGroup.none &&
                  (index == 0 ||
                      fileGroupKey(page.items[index - 1], _group) !=
                          fileGroupKey(page.items[index], _group)))
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Text(
                    fileGroupTitle(
                      context,
                      fileGroupKey(page.items[index], _group),
                    ),
                    key: Key(
                      'filesGroup:${fileGroupKey(page.items[index], _group)}',
                    ),
                    style: FamiliarEditorialType.section(context),
                  ),
                )
              else if (index > 0)
                const FamiliarEditorialDivider(),
              _FileRow(
                file: page.items[index],
                scope: _scope,
                scopeLabel: _scopeLabel(context),
                manageable: manageable,
                isCurrent: isCurrent,
                locationLabel: searchAllFolders
                    ? [
                        _scopeLabel(context),
                        ...?page.folderTrails[page.items[index].id]?.map(
                          (entry) => entry.name,
                        ),
                      ].join(' › ')
                    : null,
                onOpenFolder: (folder) {
                  if (!isCurrent()) return;
                  final trail = searchAllFolders
                      ? page!.folderTrails[folder.id]
                      : null;
                  if (searchAllFolders && trail == null) return;
                  _navigate(folder: folder, trail: trail);
                },
              ),
            ],
            if (page.items.length < page.total)
              FamiliarTextButton(
                key: const Key('filesMore'),
                onPressed: () => _updateView(() => _limit += 20),
                child: Text(fileText(context, 'Show more', 'Показать больше')),
              ),
          ],
        ],
      );
    },
  );
}

String fileSortLabel(BuildContext context, FileSort sort) => switch (sort) {
  FileSort.nameAscending => fileText(context, 'Name A–Z', 'Имя А–Я'),
  FileSort.nameDescending => fileText(context, 'Name Z–A', 'Имя Я–А'),
  FileSort.kind => fileText(context, 'Type', 'Тип'),
  FileSort.newestRevision => fileText(
    context,
    'Revision (high first)',
    'Версия (сначала новые)',
  ),
};

String fileGroupLabel(BuildContext context, FileGroup group) => switch (group) {
  FileGroup.none => fileText(context, 'No groups', 'Без групп'),
  FileGroup.kind => fileText(context, 'By type', 'По типу'),
  FileGroup.extension => fileText(context, 'By extension', 'По расширению'),
};

String fileGroupTitle(BuildContext context, String key) {
  if (key == 'folder') return fileText(context, 'Folders', 'Папки');
  if (key.startsWith('ext:')) {
    final extension = key.substring(4);
    return extension.isEmpty
        ? fileText(context, 'No extension', 'Без расширения')
        : '.$extension';
  }
  return switch (key) {
    'kind:text' => fileText(context, 'Text', 'Текст'),
    'kind:markdown' => 'Markdown',
    'kind:code' => fileText(context, 'Code', 'Код'),
    'kind:photo' => fileText(context, 'Images', 'Изображения'),
    'kind:video' => fileText(context, 'Video', 'Видео'),
    _ => fileText(context, 'Other files', 'Другие файлы'),
  };
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.file,
    required this.scope,
    required this.scopeLabel,
    required this.manageable,
    required this.onOpenFolder,
    required this.isCurrent,
    this.locationLabel,
  });
  final DemoFile file;
  final FileScope scope;
  final String scopeLabel;
  final bool manageable;
  final String? locationLabel;
  final bool Function() isCurrent;
  final ValueChanged<DemoFile> onOpenFolder;

  @override
  Widget build(BuildContext context) => FamiliarTile(
    key: Key('fileRow:${file.id}'),
    contentPadding: EdgeInsets.zero,
    leading: FamiliarIcon(switch (file.kind) {
      FileKind.folder => FamiliarGlyph.folderOutlined,
      FileKind.photo => FamiliarGlyph.imageOutlined,
      FileKind.video => FamiliarGlyph.movieOutlined,
      FileKind.code => FamiliarGlyph.code,
      _ => FamiliarGlyph.descriptionOutlined,
    }),
    title: Text(file.name),
    subtitle: Text(
      file.kind == FileKind.folder
          ? locationLabel ?? scopeLabel
          : '${locationLabel ?? scopeLabel} · ${file.kind.name} · v${file.revision}',
    ),
    trailing: manageable && file.kind != FileKind.folder
        ? FamiliarIconButton(
            key: Key('fileActions:${file.id}'),
            icon: const FamiliarIcon(FamiliarGlyph.tune),
            tooltip: fileText(context, 'File actions', 'Действия с файлом'),
            onPressed: () {
              if (!context.mounted || !isCurrent() || file.scope != scope) {
                return;
              }
              pushFilesRoute(
                context,
                context.read<FilesBloc>(),
                context.read<AuthBloc?>(),
                FileManagementScreen(file: file, scopeLabel: scopeLabel),
              );
            },
          )
        : const FamiliarIcon(FamiliarGlyph.chevronRight),
    onTap: () {
      if (!context.mounted || !isCurrent() || file.scope != scope) return;
      if (file.kind == FileKind.folder) {
        onOpenFolder(file);
      } else {
        pushFilesRoute(
          context,
          context.read<FilesBloc>(),
          context.read<AuthBloc?>(),
          FileViewer(scope: scope, id: file.id, scopeLabel: scopeLabel),
        );
      }
    },
  );
}

class _FileViewOptions extends StatefulWidget {
  const _FileViewOptions({required this.sort, required this.group});
  final FileSort sort;
  final FileGroup group;

  @override
  State<_FileViewOptions> createState() => _FileViewOptionsState();
}

class _FileViewOptionsState extends State<_FileViewOptions> {
  late FileSort _sort = widget.sort;
  late FileGroup _group = widget.group;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            fileText(context, 'Sort', 'Сортировка'),
            style: FamiliarEditorialType.detail(context),
          ),
          for (final sort in FileSort.values)
            FamiliarTile(
              key: Key('filesSort:${sort.name}'),
              contentPadding: EdgeInsets.zero,
              title: Text(fileSortLabel(context, sort)),
              selected: _sort == sort,
              trailing: FamiliarIcon(
                _sort == sort
                    ? FamiliarGlyph.check
                    : FamiliarGlyph.radioButtonUnchecked,
              ),
              onTap: () => setState(() => _sort = sort),
            ),
          const SizedBox(height: 12),
          Text(
            fileText(context, 'Group view', 'Группы'),
            style: FamiliarEditorialType.section(context),
          ),
          for (final group in FileGroup.values)
            FamiliarTile(
              key: Key('filesGroupOption:${group.name}'),
              contentPadding: EdgeInsets.zero,
              title: Text(fileGroupLabel(context, group)),
              selected: _group == group,
              trailing: FamiliarIcon(
                _group == group
                    ? FamiliarGlyph.check
                    : FamiliarGlyph.radioButtonUnchecked,
              ),
              onTap: () => setState(() => _group = group),
            ),
          const SizedBox(height: 12),
          Text(
            fileText(
              context,
              'View only. No files are moved by sorting or grouping.',
              'Только отображение. Сортировка и группы не перемещают файлы.',
            ),
            style: FamiliarEditorialType.secondary(context),
          ),
          const SizedBox(height: 12),
          FamiliarFilledButton(
            key: const Key('filesApplyViewOptions'),
            onPressed: () => Navigator.pop(context, (_sort, _group)),
            child: Text(fileText(context, 'Apply view', 'Применить вид')),
          ),
        ],
      ),
    ),
  );
}

class FileViewer extends StatelessWidget {
  const FileViewer({
    required this.scope,
    required this.id,
    required this.scopeLabel,
    super.key,
  });
  final FileScope scope;
  final String id, scopeLabel;
  @override
  Widget build(BuildContext context) {
    DemoFile? file;
    try {
      file = context.read<FilesBloc>().read(scope, id);
    } on FilesException {
      /* Scope unavailable; never fall back. */
    }
    if (file == null || file.kind == FileKind.folder) {
      return GlassFeaturePage(
        title: fileText(context, 'File unavailable', 'Файл недоступен'),
        children: const [],
      );
    }
    return _FileContent(
      key: ValueKey(file.id),
      file: file,
      scopeLabel: scopeLabel,
    );
  }
}

class _FileContent extends StatefulWidget {
  const _FileContent({required this.file, required this.scopeLabel, super.key});
  final DemoFile file;
  final String scopeLabel;
  @override
  State<_FileContent> createState() => _FileContentState();
}

class _FileContentState extends State<_FileContent> {
  late DemoFile _file = widget.file;
  late final _controller = widget.file.kind == FileKind.text
      ? TextEditingController(text: widget.file.text)
      : SyntaxEditingController(
          text: widget.file.text,
          code: widget.file.kind == FileKind.code,
        );
  bool _editing = false, _confirming = false;
  String? _notice;
  bool get _dirty => _editing && _controller.text != _file.text;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    try {
      final file = context.read<FilesBloc>().save(
        _file.scope,
        _file.id,
        _file.revision,
        _controller.text,
      );
      FocusScope.of(context).unfocus();
      setState(() {
        _file = file;
        _editing = false;
        _notice = fileText(
          context,
          'Saved locally • demo',
          'Сохранено локально • демо',
        );
      });
    } on FilesException {
      setState(
        () => _notice = fileText(
          context,
          'Save declined. Check the current revision.',
          'Сохранение отклонено. Проверьте текущую версию.',
        ),
      );
    }
  }

  Future<void> _discard({bool leave = false}) async {
    if (_confirming) return;
    if (_dirty) {
      _confirming = true;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => FamiliarDialog(
          title: Text(
            fileText(
              context,
              'Discard unsaved changes?',
              'Отменить несохранённые изменения?',
            ),
          ),
          actions: [
            FamiliarTextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(
                fileText(context, 'Keep editing', 'Продолжить редактирование'),
              ),
            ),
            FamiliarFilledButton(
              key: const Key('fileDiscardConfirm'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(fileText(context, 'Discard', 'Отменить')),
            ),
          ],
        ),
      );
      _confirming = false;
      if (!mounted || confirmed != true) return;
    }
    setState(() {
      _controller.text = _file.text;
      _editing = false;
      _notice = null;
    });
    if (leave && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_dirty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _discard(leave: true);
    },
    child: GlassFeaturePage(
      title: _file.name,
      trailing: _file.editable
          ? FamiliarTextButton(
              key: Key(_editing ? 'fileSave' : 'fileEdit'),
              onPressed: _editing
                  ? (_dirty ? _save : null)
                  : () => setState(() {
                      _editing = true;
                      _notice = null;
                    }),
              child: Text(
                _editing
                    ? fileText(context, 'Save', 'Сохранить')
                    : fileText(context, 'Edit', 'Изменить'),
              ),
            )
          : null,
      children: [
        Text(widget.scopeLabel, key: const Key('fileViewerScope')),
        Text(
          fileText(
            context,
            'Synthetic fixture only • current session',
            'Демо-пример • только текущий сеанс',
          ),
        ),
        Text('v${_file.revision}', key: const Key('fileRevision')),
        const SizedBox(height: 8),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_file.editable) ...[
                if (_editing)
                  Text(
                    fileText(
                      context,
                      _dirty ? 'Unsaved changes' : 'No changes',
                      _dirty ? 'Не сохранено' : 'Без изменений',
                    ),
                    key: const Key('fileDirty'),
                  ),
                FamiliarTextField(
                  key: const Key('fileBody'),
                  controller: _controller,
                  readOnly: !_editing,
                  maxLength: 16000,
                  minLines: 8,
                  maxLines: 18,
                  onChanged: (_) => setState(() => _notice = null),
                  style: _file.kind == FileKind.text
                      ? null
                      : const TextStyle(fontFamily: 'monospace'),
                  keyboardType: TextInputType.multiline,
                  decoration: const InputDecoration(border: InputBorder.none),
                ),
                if (_editing)
                  FamiliarTextButton(
                    key: const Key('fileDiscard'),
                    onPressed: _discard,
                    child: Text(
                      fileText(
                        context,
                        'Discard changes',
                        'Отменить изменения',
                      ),
                    ),
                  ),
              ] else if (_file.kind == FileKind.photo) ...[
                Text(
                  fileText(
                    context,
                    'Original synthetic illustration, not an uploaded photo',
                    'Синтетическая иллюстрация, не загруженная фотография',
                  ),
                ),
                const SizedBox(height: 8),
                const AspectRatio(
                  aspectRatio: 1.6,
                  child: CustomPaint(painter: _Illustration()),
                ),
              ] else
                Text(
                  fileText(
                    context,
                    'Preview unavailable. No media playback or file execution.',
                    'Просмотр недоступен. Нет воспроизведения или запуска файлов.',
                  ),
                  key: const Key('fileUnsupported'),
                ),
              if (_notice != null) Text(_notice!, key: const Key('fileNotice')),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Original local vector sample: no media, external content or file access.
class _Illustration extends CustomPainter {
  const _Illustration();
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = const Color(0xFFFFE6EF));
    canvas.drawCircle(
      Offset(size.width * .73, size.height * .25),
      size.height * .13,
      Paint()..color = const Color(0xFFF9C76F),
    );
    for (final (base, peak, color) in [
      (.55, .28, const Color(0xFFBFA8D5)),
      (.75, .48, const Color(0xFF7C9FAD)),
    ]) {
      final path = Path()
        ..moveTo(0, size.height * base)
        ..lineTo(size.width * .30, size.height * peak)
        ..lineTo(size.width * .65, size.height * base)
        ..lineTo(size.width, size.height * (peak + .1))
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _Illustration oldDelegate) => false;
}
