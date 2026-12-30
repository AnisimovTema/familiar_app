import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';

import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_editorial.dart';
import '../../../shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../../auth/presentation/auth_bloc.dart';
import '../domain/files.dart';
import 'files_bloc.dart';
import 'files_navigation.dart';

String fileOperationLabel(BuildContext context, FileOperationKind kind) =>
    switch (kind) {
      FileOperationKind.copy => fileText(context, 'Copy', 'Копировать'),
      FileOperationKind.move => fileText(context, 'Move', 'Переместить'),
      FileOperationKind.trash => fileText(
        context,
        'Move to trash',
        'В корзину',
      ),
      FileOperationKind.restore => fileText(context, 'Restore', 'Восстановить'),
    };

String fileOperationFailure(BuildContext context, FileFailure failure) =>
    switch (failure) {
      FileFailure.collision => fileText(
        context,
        'A file with this name already exists. Nothing was overwritten.',
        'Файл с таким именем уже есть. Перезаписи не было.',
      ),
      FileFailure.stale || FileFailure.expired => fileText(
        context,
        'This preview is out of date. Review a new one.',
        'Предпросмотр устарел. Проверьте новый.',
      ),
      FileFailure.protectedOriginal => fileText(
        context,
        'Uploaded originals are protected.',
        'Исходные загрузки защищены.',
      ),
      _ => fileText(
        context,
        'Operation unavailable. Nothing was changed.',
        'Операция недоступна. Ничего не изменилось.',
      ),
    };

/// A local demo confirmation screen. One exact source revision and one
/// destination are reviewed before applying; back/lock discards the plan.
class FileManagementScreen extends StatefulWidget {
  const FileManagementScreen({
    required this.file,
    required this.scopeLabel,
    this.restoring = false,
    super.key,
  });
  final DemoFile file;
  final String scopeLabel;
  final bool restoring;

  @override
  State<FileManagementScreen> createState() => _FileManagementScreenState();
}

class _FileManagementScreenState extends State<FileManagementScreen> {
  FilesBloc? _bloc;
  FileOperationKind? _kind;
  FileOperationPlan? _plan;
  FileFailure? _failure;
  FileOperationReceipt? _receipt;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bloc = context.read<FilesBloc>();
    if (!_initialized && widget.restoring) {
      _kind = FileOperationKind.restore;
      _prepare(FileOperationKind.restore, null);
    }
    _initialized = true;
  }

  void _discardPlan() {
    final plan = _plan;
    if (plan != null) _bloc?.reject(plan);
    _plan = null;
  }

  void _prepare(FileOperationKind kind, String? destination) {
    _discardPlan();
    _failure = null;
    try {
      _plan = _bloc!.preview(
        widget.file,
        kind,
        destinationParentId: destination,
      );
    } on FilesException catch (error) {
      _failure = error.failure;
    }
  }

  void _choose(FileOperationKind kind) {
    HapticFeedback.selectionClick();
    setState(() {
      _discardPlan();
      _kind = kind;
      _failure = null;
      if (kind == FileOperationKind.trash) _prepare(kind, null);
    });
  }

  void _confirm() {
    final plan = _plan;
    if (plan == null) return;
    try {
      final result = _bloc!.commit(plan);
      HapticFeedback.selectionClick();
      setState(() {
        _receipt = result;
        _plan = null;
        _failure = null;
      });
    } on FilesException catch (error) {
      setState(() {
        _plan = null;
        _failure = error.failure;
      });
    }
  }

  @override
  void dispose() {
    _discardPlan();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kind = _kind;
    final plan = _plan;
    final receipt = _receipt;
    final failure = _failure;
    final chooseDestination =
        plan == null &&
        receipt == null &&
        (kind == FileOperationKind.copy || kind == FileOperationKind.move);
    final working = _bloc?.canManage(widget.file.scope) ?? false;
    List<DemoFile> destinations = const [];
    if (chooseDestination && working) {
      try {
        destinations = _bloc!.destinations(widget.file.scope);
      } on FilesException {
        // Never fall back to another scope.
      }
    }
    return GlassFeaturePage(
      title: fileText(context, 'File actions', 'Действия с файлом'),
      editorialHeader: true,
      maxContentWidth: 640,
      children: [
        Text(
          fileText(
            context,
            'Local demo only · no actual filesystem changes',
            'Только локальное демо · реальные файлы не изменяются',
          ),
          style: FamiliarEditorialType.secondary(context),
        ),
        const SizedBox(height: 12),
        FamiliarEditorialSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.file.name,
                style: FamiliarEditorialType.detail(context),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.scopeLabel} · v${widget.file.revision}',
                style: FamiliarEditorialType.meta(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (receipt != null) ...[
          Text(
            fileText(
              context,
              'Applied to demo data',
              'Выполнено в демо-данных',
            ),
            key: const Key('fileOperationReceipt'),
            style: FamiliarEditorialType.section(context),
          ),
          Text(
            '${fileOperationLabel(context, receipt.kind)} · ${receipt.file.name} · v${receipt.file.revision}',
          ),
          const SizedBox(height: 12),
          FamiliarFilledButton(
            key: const Key('fileOperationDone'),
            onPressed: () => Navigator.pop(context),
            child: Text(fileText(context, 'Done', 'Готово')),
          ),
        ] else if (!working) ...[
          Text(
            fileText(
              context,
              'File management unavailable',
              'Управление файлами недоступно',
            ),
            key: const Key('fileManagementUnavailable'),
          ),
        ] else ...[
          if (!widget.restoring && plan == null) ...[
            Text(
              fileText(context, 'Choose action', 'Выберите действие'),
              style: FamiliarEditorialType.section(context),
            ),
            for (final option in [
              FileOperationKind.copy,
              FileOperationKind.move,
              FileOperationKind.trash,
            ]) ...[
              FamiliarTile(
                key: Key('fileOperation:${option.name}'),
                contentPadding: EdgeInsets.zero,
                title: Text(fileOperationLabel(context, option)),
                leading: FamiliarIcon(
                  option == FileOperationKind.trash
                      ? FamiliarGlyph.deleteOutline
                      : FamiliarGlyph.folderOutlined,
                ),
                selected: kind == option,
                trailing: FamiliarIcon(
                  kind == option
                      ? FamiliarGlyph.check
                      : FamiliarGlyph.chevronRight,
                ),
                onTap: () => _choose(option),
              ),
              const FamiliarEditorialDivider(),
            ],
            const SizedBox(height: 12),
          ],
          if (chooseDestination) ...[
            Text(
              fileText(
                context,
                'Destination in this scope',
                'Место в этой области',
              ),
              style: FamiliarEditorialType.section(context),
            ),
            FamiliarTile(
              key: const Key('fileDestination:root'),
              contentPadding: EdgeInsets.zero,
              title: Text(fileText(context, 'Root folder', 'Корневая папка')),
              leading: const FamiliarIcon(FamiliarGlyph.folderOutlined),
              trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
              onTap: () => setState(() => _prepare(kind!, null)),
            ),
            for (final folder in destinations)
              FamiliarTile(
                key: Key('fileDestination:${folder.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text(folder.name),
                leading: const FamiliarIcon(FamiliarGlyph.folderOutlined),
                trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                onTap: () => setState(() => _prepare(kind!, folder.id)),
              ),
            const SizedBox(height: 12),
          ],
          if (failure != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                fileOperationFailure(context, failure),
                key: const Key('fileOperationFailure'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (plan != null) ...[
            FamiliarEditorialSurface(
              key: const Key('fileOperationPreview'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    fileText(
                      context,
                      'Review exact change',
                      'Проверьте изменение',
                    ),
                    style: FamiliarEditorialType.section(context),
                  ),
                  const SizedBox(height: 8),
                  Text(fileOperationLabel(context, plan.kind)),
                  Text('${plan.sourceName} · v${plan.sourceRevision}'),
                  if (plan.kind != FileOperationKind.trash)
                    Text(
                      fileText(
                        context,
                        'To: ${plan.destinationName ?? 'Root folder'}',
                        'В: ${plan.destinationName ?? 'Корневая папка'}',
                      ),
                    )
                  else
                    Text(
                      fileText(
                        context,
                        'To: demo trash (restore is possible)',
                        'В: демо-корзину (можно восстановить)',
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    fileText(
                      context,
                      'No overwrite, no permanent deletion, no real file changes.',
                      'Без перезаписи, окончательного удаления или реальных изменений.',
                    ),
                    style: FamiliarEditorialType.secondary(context),
                  ),
                  const SizedBox(height: 12),
                  FamiliarFilledButton(
                    key: const Key('fileOperationConfirm'),
                    onPressed: _confirm,
                    child: Text(
                      fileText(
                        context,
                        'Apply demo change',
                        'Применить в демо',
                      ),
                    ),
                  ),
                  FamiliarTextButton(
                    key: const Key('fileOperationCancel'),
                    onPressed: () => setState(() {
                      _discardPlan();
                      _kind = null;
                    }),
                    child: Text(fileText(context, 'Cancel', 'Отмена')),
                  ),
                ],
              ),
            ),
          ] else if (widget.restoring)
            FamiliarTextButton(
              key: const Key('fileRestorePreview'),
              onPressed: () =>
                  setState(() => _prepare(FileOperationKind.restore, null)),
              child: Text(
                fileText(context, 'Review restore', 'Проверить восстановление'),
              ),
            ),
        ],
      ],
    );
  }
}

class FileTrashScreen extends StatelessWidget {
  const FileTrashScreen({
    required this.scope,
    required this.scopeLabel,
    super.key,
  });
  final FileScope scope;
  final String scopeLabel;

  @override
  Widget build(BuildContext context) => BlocBuilder<FilesBloc, int>(
    builder: (context, _) {
      final bloc = context.read<FilesBloc>();
      List<DemoFile>? items;
      try {
        items = bloc.trash(scope);
      } on FilesException {
        // No other scope fallback.
      }
      return GlassFeaturePage(
        title: fileText(context, 'Demo trash', 'Демо-корзина'),
        editorialHeader: true,
        maxContentWidth: 640,
        children: [
          Text(scopeLabel, style: FamiliarEditorialType.secondary(context)),
          Text(
            fileText(
              context,
              'Restorable session-local fixtures only. No permanent purge.',
              'Только восстанавливаемые демо-записи текущей сессии. Без окончательного удаления.',
            ),
            style: FamiliarEditorialType.secondary(context),
          ),
          const SizedBox(height: 12),
          if (items == null)
            Text(fileText(context, 'Trash unavailable', 'Корзина недоступна'))
          else if (items.isEmpty)
            Text(
              fileText(context, 'Trash is empty', 'Корзина пуста'),
              key: const Key('filesTrashEmpty'),
            )
          else
            for (final file in items) ...[
              FamiliarTile(
                key: Key('fileTrashRow:${file.id}'),
                contentPadding: EdgeInsets.zero,
                leading: const FamiliarIcon(FamiliarGlyph.descriptionOutlined),
                title: Text(file.name),
                subtitle: Text(
                  fileText(
                    context,
                    'Review restore',
                    'Проверить восстановление',
                  ),
                ),
                trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                onTap: () => pushFilesRoute(
                  context,
                  bloc,
                  context.read<AuthBloc?>(),
                  FileManagementScreen(
                    file: file,
                    scopeLabel: scopeLabel,
                    restoring: true,
                  ),
                ),
              ),
              const FamiliarEditorialDivider(),
            ],
        ],
      );
    },
  );
}
