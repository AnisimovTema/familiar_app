import 'package:familiar/shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_fields.dart';
import '../../../shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';

import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../../../shared/presentation/syntax_editing_controller.dart';
import '../../auth/presentation/auth_bloc.dart';
import '../domain/files.dart';
import 'files_bloc.dart';

String fileText(BuildContext context, String en, String ru) =>
    Localizations.localeOf(context).languageCode == 'ru' ? ru : en;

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

void pushFilesRoute(
  BuildContext context,
  FilesBloc bloc,
  AuthBloc? auth,
  Widget page,
) {
  if (bloc.isClosed ||
      (auth != null && auth.state.stage != AuthStage.unlocked)) {
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: auth == null
            ? page
            : BlocProvider.value(
                value: auth,
                child: BlocBuilder<AuthBloc, AuthState>(
                  builder: (_, state) => state.stage == AuthStage.unlocked
                      ? page
                      : const SizedBox.shrink(),
                ),
              ),
      ),
    ),
  );
}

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
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _navigate({FileScope? scope, int? depth, DemoFile? folder}) {
    HapticFeedback.selectionClick();
    setState(() {
      if (scope != null && widget.project == null) {
        _scope = scope;
        _folders.clear();
      }
      if (depth != null) _folders.removeRange(depth, _folders.length);
      if (folder != null &&
          folder.scope == _scope &&
          folder.kind == FileKind.folder) {
        _folders.add(folder);
      }
      _search.clear();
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
      FilePage? page;
      try {
        page = bloc.list(
          _scope,
          folderId: _folders.lastOrNull?.id,
          query: _search.text,
          limit: _limit,
        );
      } on FilesException {
        // Never substitute another scope on failure.
      }
      return GlassFeaturePage(
        title: fileText(context, 'Files', 'Файлы'),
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
          if (widget.project == null)
            GlassPanel(
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  FamiliarChoiceChip(
                    key: const Key('filesPersonal'),
                    label: Text(
                      fileText(
                        context,
                        'User uploads',
                        'Загрузки пользователя',
                      ),
                    ),
                    selected: _scope.origin == FileOrigin.personal,
                    onSelected: (_) =>
                        _navigate(scope: const FileScope.personal()),
                  ),
                  FamiliarChoiceChip(
                    key: const Key('filesAssistant'),
                    label: Text(
                      fileText(context, 'Assistessa files', 'Файлы Ассистессы'),
                    ),
                    selected: _scope.origin == FileOrigin.assistant,
                    onSelected: (_) =>
                        _navigate(scope: const FileScope.assistant()),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                  onChanged: (_) => setState(() => _limit = 20),
                  decoration: InputDecoration(
                    prefixIcon: const FamiliarIcon(FamiliarGlyph.search),
                    counterText: '',
                    hintText: fileText(
                      context,
                      'Search this folder',
                      'Поиск в этой папке',
                    ),
                  ),
                ),
              ],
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
            for (final file in page.items)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: GlassPanel(
                  padding: EdgeInsets.zero,
                  child: FamiliarTile(
                    key: Key('fileRow:${file.id}'),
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
                          ? _scopeLabel(context)
                          : '${_scopeLabel(context)} · ${file.kind.name} · v${file.revision}',
                    ),
                    trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                    onTap: () {
                      if (file.scope != _scope) return;
                      if (file.kind == FileKind.folder) {
                        _navigate(folder: file);
                      } else {
                        pushFilesRoute(
                          context,
                          bloc,
                          context.read<AuthBloc?>(),
                          FileViewer(
                            scope: _scope,
                            id: file.id,
                            scopeLabel: _scopeLabel(context),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ),
            if (page.items.length < page.total)
              FamiliarTextButton(
                key: const Key('filesMore'),
                onPressed: () => setState(() => _limit += 20),
                child: Text(fileText(context, 'Show more', 'Показать больше')),
              ),
          ],
        ],
      );
    },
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
