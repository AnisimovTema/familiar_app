import 'package:familiar/shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../domain/quick_notes.dart';
import 'quick_note_editor.dart';
import 'quick_note_labels.dart';
import 'quick_notes_bloc.dart';

class QuickNotesScreen extends StatefulWidget {
  const QuickNotesScreen({
    required this.scope,
    required this.scopeLabel,
    super.key,
  });
  final QuickNoteScope scope;
  final String scopeLabel;
  @override
  State<QuickNotesScreen> createState() => _QuickNotesScreenState();
}

class _QuickNotesScreenState extends State<QuickNotesScreen> {
  late final TextEditingController _search;
  late bool _archive;
  @override
  void initState() {
    super.initState();
    final bloc = context.read<QuickNotesBloc>();
    final page = bloc.state.page(widget.scope);
    _search = TextEditingController(
      text: page?.query ?? bloc.requestedQuery(widget.scope),
    );
    _archive = page?.archived ?? bloc.requestedArchive(widget.scope);
    bloc.add(QuickNotesOpened(widget.scope));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openEditor([QuickNote? note]) {
    final bloc = context.read<QuickNotesBloc>();
    if (note != null && note.scope != widget.scope) return;
    final readOnly =
        _archive ||
        note?.archived == true ||
        (note != null &&
            (note.draft.title.length > 120 ||
                note.draft.body.length > 16000)) ||
        _archive ||
        !bloc.canWrite(widget.scope) ||
        bloc.state.pending.containsKey(widget.scope);
    if (note == null && readOnly) return;
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BlocProvider.value(
          value: bloc,
          child: QuickNoteEditor(
            scope: widget.scope,
            scopeLabel: widget.scopeLabel,
            note: note,
            readOnly: readOnly,
          ),
        ),
      ),
    );
  }

  Future<void> _changeArchive(QuickNote note) async {
    if (note.scope != widget.scope) return;
    final ru = notesRu(context), restore = note.archived;
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => FamiliarDialog(
        title: Text(
          restore
              ? (ru ? 'Восстановить заметку?' : 'Restore note?')
              : (ru ? 'Архивировать заметку?' : 'Archive note?'),
        ),
        content: Text(note.title),
        actions: [
          FamiliarTextButton(
            key: const Key('noteArchiveCancel'),
            onPressed: () => Navigator.pop(context, false),
            child: Text(ru ? 'Отмена' : 'Cancel'),
          ),
          FamiliarFilledButton(
            key: const Key('noteArchiveConfirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              restore
                  ? (ru ? 'Восстановить' : 'Restore')
                  : (ru ? 'Архивировать' : 'Archive'),
            ),
          ),
        ],
      ),
    );
    if (!mounted || approved != true) return;
    HapticFeedback.selectionClick();
    final bloc = context.read<QuickNotesBloc>();
    if (bloc.state.pending.containsKey(widget.scope)) return;
    bloc.add(
      QuickNoteArchived(
        widget.scope,
        request: Object(),
        id: note.id,
        expectedRevision: note.revision,
        restore: restore,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ru = notesRu(context), theme = Theme.of(context);
    final bloc = context.read<QuickNotesBloc>();
    return BlocConsumer<QuickNotesBloc, QuickNotesState>(
      listenWhen: (previous, current) =>
          (current.errors[widget.scope] == QuickNoteFailureKind.revoked &&
              previous.errors[widget.scope] != QuickNoteFailureKind.revoked) ||
          (current.result != null &&
              current.result!.scope == widget.scope &&
              !identical(current.result, previous.result)),
      listener: (context, state) {
        if (state.errors[widget.scope] == QuickNoteFailureKind.revoked) {
          closeRevokedNotesOverlays(context, closeSelf: false);
          return;
        }
        final result = state.result!;
        if (!result.succeeded && result.operation == QuickNoteOperation.save) {
          return;
        }
        final local = bloc.isDemo;
        final text = !result.succeeded
            ? noteFailure(result.failure, ru)
            : switch (result.operation) {
                QuickNoteOperation.save =>
                  local
                      ? (ru
                            ? 'Сохранено локально · демо'
                            : 'Saved locally · demo')
                      : (ru ? 'Сохранение подтверждено' : 'Save confirmed'),
                QuickNoteOperation.archive =>
                  local
                      ? (ru
                            ? 'Архивировано локально · демо'
                            : 'Archived locally · demo')
                      : (ru ? 'Архивация подтверждена' : 'Archive confirmed'),
                QuickNoteOperation.restore =>
                  local
                      ? (ru
                            ? 'Восстановлено локально · демо'
                            : 'Restored locally · demo')
                      : (ru
                            ? 'Восстановление подтверждено'
                            : 'Restore confirmed'),
              };
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(text)));
      },
      builder: (context, state) {
        final page = state.page(widget.scope),
            pending = state.pending[widget.scope];
        final error = state.errors[widget.scope];
        final denied =
            error == QuickNoteFailureKind.revoked ||
            error == QuickNoteFailureKind.invalidScope;
        final canMutate =
            pending == null && !denied && bloc.canWrite(widget.scope);
        return GlassFeaturePage(
          title: ru ? 'Быстрые заметки' : 'Quick notes',
          trailing: FamiliarIconButton(
            key: const Key('noteCreate'),
            tooltip: ru ? 'Новая заметка' : 'New note',
            onPressed: canMutate && !_archive ? _openEditor : null,
            icon: const FamiliarIcon(FamiliarGlyph.editNote),
          ),
          children: [
            Text(
              widget.scopeLabel,
              key: const Key('notesScope'),
              style: theme.textTheme.titleMedium,
            ),
            Text(
              bloc.isDemo
                  ? (ru
                        ? 'Демо · отдельные заметки, не задачи и не файлы проекта.'
                        : 'Demo · separate notes, not tasks or project files.')
                  : (ru
                        ? 'Изолированный контур синхронизации · только эта область.'
                        : 'Scoped notes sync lab · this scope only.'),
              style: theme.textTheme.labelMedium,
            ),
            const SizedBox(height: 8),
            if (pending != null) ...[
              GlassPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      pending.status == NotesPendingStatus.unconfirmed
                          ? (ru
                                ? 'Результат не подтверждён'
                                : 'Outcome unconfirmed')
                          : (ru
                                ? 'Ожидание подтверждения'
                                : 'Waiting for receipt'),
                      key: const Key('notesPending'),
                    ),
                    if (pending.status == NotesPendingStatus.unconfirmed)
                      FamiliarTextButton(
                        key: const Key('notesRecover'),
                        onPressed: () =>
                            bloc.add(QuickNoteRecover(widget.scope)),
                        child: Text(
                          ru
                              ? 'Проверить исходную операцию'
                              : 'Recover original operation',
                        ),
                      ),
                    if (pending.status == NotesPendingStatus.unconfirmed)
                      FamiliarTextButton(
                        key: const Key('notesRetryOriginal'),
                        onPressed: () =>
                            bloc.add(QuickNoteRetryOriginal(widget.scope)),
                        child: Text(
                          ru
                              ? 'Повторить с тем же ID операции'
                              : 'Retry the same operation ID',
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (denied)
              Text(noteFailure(error, ru), key: const Key('notesScopeDenied'))
            else ...[
              GlassPanel(
                padding: const EdgeInsets.all(8),
                child: Column(
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        FamiliarChoiceChip(
                          key: const Key('notesActive'),
                          label: Text(ru ? 'Активные' : 'Active'),
                          selected: !_archive,
                          onSelected: (_) {
                            setState(() => _archive = false);
                            bloc.add(
                              QuickNotesArchiveFilter(widget.scope, false),
                            );
                          },
                        ),
                        FamiliarChoiceChip(
                          key: const Key('notesArchive'),
                          label: Text(ru ? 'Архив' : 'Archive'),
                          selected: _archive,
                          onSelected: (_) {
                            setState(() => _archive = true);
                            bloc.add(
                              QuickNotesArchiveFilter(widget.scope, true),
                            );
                          },
                        ),
                      ],
                    ),
                    FamiliarTextField(
                      key: const Key('notesSearch'),
                      controller: _search,
                      maxLength: 120,
                      decoration: InputDecoration(
                        prefixIcon: const FamiliarIcon(FamiliarGlyph.search),
                        hintText: ru
                            ? 'Поиск в этой области'
                            : 'Search this scope',
                        counterText: '',
                        suffixIcon: FamiliarIconButton(
                          key: const Key('notesClearSearch'),
                          tooltip: ru ? 'Очистить' : 'Clear',
                          icon: const FamiliarIcon(FamiliarGlyph.clear),
                          onPressed: () {
                            _search.clear();
                            bloc.add(QuickNotesSearched(widget.scope, ''));
                          },
                        ),
                      ),
                      onChanged: (value) =>
                          bloc.add(QuickNotesSearched(widget.scope, value)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (error != null) ...[
                Text(noteFailure(error, ru), key: const Key('notesLoadError')),
                FamiliarTextButton(
                  onPressed: () => bloc.add(QuickNotesOpened(widget.scope)),
                  child: Text(ru ? 'Обновить' : 'Refresh'),
                ),
              ] else if (page == null)
                Text(ru ? 'Загрузка списка…' : 'Loading list…')
              else ...[
                Text(
                  page.total == null
                      ? (ru
                            ? '${page.items.length} заметок загружено'
                            : '${page.items.length} notes loaded')
                      : (ru
                            ? '${page.items.length} из ${page.total} заметок'
                            : '${page.items.length} of ${page.total} notes'),
                  key: const Key('notesCount'),
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 8),
                if (page.items.isEmpty)
                  GlassPanel(child: Text(ru ? 'Заметок нет' : 'No notes')),
                for (final note in page.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GlassPanel(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: FamiliarTile(
                        key: Key('noteItem:${note.id}'),
                        contentPadding: const EdgeInsets.only(
                          left: 8,
                          right: 2,
                        ),
                        title: Text(
                          note.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (note.draft.body.trim().isNotEmpty)
                              Text(
                                note.draft.body,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            Text(
                              noteDate(context, note.updatedAt),
                              style: theme.textTheme.labelSmall,
                            ),
                            if (note.draft.format == QuickNoteFormat.markdown)
                              const Text('Markdown'),
                          ],
                        ),
                        trailing: FamiliarIconButton(
                          key: Key('noteArchive:${note.id}'),
                          tooltip: note.archived
                              ? (ru ? 'Восстановить заметку' : 'Restore note')
                              : (ru ? 'Архивировать заметку' : 'Archive note'),
                          icon: Icon(
                            note.archived
                                ? Icons.unarchive_outlined
                                : Icons.archive_outlined,
                            size: 20,
                          ),
                          onPressed: canMutate
                              ? () => _changeArchive(note)
                              : null,
                        ),
                        onTap: !denied ? () => _openEditor(note) : null,
                      ),
                    ),
                  ),
                if (page.hasMore && page.limit < 1000)
                  FamiliarOutlinedButton(
                    key: const Key('notesMore'),
                    onPressed: state.loading.contains(widget.scope)
                        ? null
                        : () => bloc.add(QuickNotesMore(widget.scope)),
                    child: Text(ru ? 'Показать больше' : 'Show more'),
                  ),
                if (page.hasMore && page.limit >= 1000)
                  Text(
                    ru
                        ? 'Уточните поиск, чтобы увидеть больше.'
                        : 'Refine the search to see more.',
                  ),
              ],
            ],
          ],
        );
      },
    );
  }
}
