import 'package:familiar/shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_fields.dart';
import '../../../shared/presentation/familiar_controls.dart';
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
  @override
  void initState() {
    super.initState();
    final bloc = context.read<QuickNotesBloc>();
    _search = TextEditingController(
      text: bloc.state.page(widget.scope)?.query ?? '',
    );
    bloc.add(QuickNotesOpened(widget.scope));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openEditor([QuickNote? note]) {
    if (note != null && note.scope != widget.scope) return;
    HapticFeedback.selectionClick();
    final bloc = context.read<QuickNotesBloc>();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BlocProvider.value(
          value: bloc,
          child: QuickNoteEditor(
            scope: widget.scope,
            scopeLabel: widget.scopeLabel,
            note: note,
          ),
        ),
      ),
    );
  }

  Future<void> _delete(QuickNote note) async {
    if (note.scope != widget.scope) return;
    final ru = notesRu(context);
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => FamiliarDialog(
        title: Text(ru ? 'Удалить заметку?' : 'Delete note?'),
        content: Text(note.title),
        actions: [
          FamiliarTextButton(
            key: const Key('noteDeleteCancel'),
            onPressed: () => Navigator.pop(context, false),
            child: Text(ru ? 'Отмена' : 'Cancel'),
          ),
          FamiliarFilledButton(
            key: const Key('noteDeleteConfirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(ru ? 'Удалить' : 'Delete'),
          ),
        ],
      ),
    );
    if (!mounted || approved != true) return;
    HapticFeedback.selectionClick();
    context.read<QuickNotesBloc>().add(
      QuickNoteDeleted(
        widget.scope,
        request: Object(),
        id: note.id,
        expectedRevision: note.revision,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ru = notesRu(context);
    final theme = Theme.of(context);
    return BlocConsumer<QuickNotesBloc, QuickNotesState>(
      listenWhen: (previous, current) =>
          current.result != null &&
          current.result!.scope == widget.scope &&
          !identical(current.result, previous.result),
      listener: (context, state) {
        final result = state.result!;
        if (!result.succeeded && result.operation == QuickNoteOperation.save) {
          return; // editor shows its own error
        }
        final text = result.succeeded
            ? (result.operation == QuickNoteOperation.save
                  ? (ru ? 'Сохранено локально · демо' : 'Saved locally · demo')
                  : (ru ? 'Удалено локально · демо' : 'Deleted locally · demo'))
            : noteFailure(result.failure, ru);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(FamiliarSnackBar(content: Text(text)));
      },
      builder: (context, state) {
        final page = state.page(widget.scope);
        return GlassFeaturePage(
          title: ru ? 'Быстрые заметки' : 'Quick notes',
          trailing: FamiliarIconButton(
            key: const Key('noteCreate'),
            tooltip: ru ? 'Новая заметка' : 'New note',
            onPressed: _openEditor,
            icon: const FamiliarIcon(FamiliarGlyph.editNote),
          ),
          children: [
            Text(
              widget.scopeLabel,
              key: const Key('notesScope'),
              style: theme.textTheme.titleMedium,
            ),
            Text(
              ru
                  ? 'Демо · отдельные заметки, не задачи и не файлы проекта.'
                  : 'Demo · separate notes, not tasks or project files.',
              style: theme.textTheme.labelMedium,
            ),
            const SizedBox(height: 8),
            GlassPanel(
              padding: const EdgeInsets.all(8),
              child: FamiliarTextField(
                key: const Key('notesSearch'),
                controller: _search,
                maxLength: 120,
                decoration: InputDecoration(
                  prefixIcon: const FamiliarIcon(FamiliarGlyph.search),
                  hintText: ru ? 'Поиск в этой области' : 'Search this scope',
                  counterText: '',
                  suffixIcon: FamiliarIconButton(
                    key: const Key('notesClearSearch'),
                    tooltip: ru ? 'Очистить' : 'Clear',
                    icon: const FamiliarIcon(FamiliarGlyph.clear),
                    onPressed: () {
                      _search.clear();
                      context.read<QuickNotesBloc>().add(
                        QuickNotesSearched(widget.scope, ''),
                      );
                    },
                  ),
                ),
                onChanged: (value) => context.read<QuickNotesBloc>().add(
                  QuickNotesSearched(widget.scope, value),
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (page == null)
              Text(ru ? 'Загрузка локального списка…' : 'Loading local list…')
            else ...[
              Text(
                ru
                    ? '${page.items.length} из ${page.total} заметок'
                    : '${page.items.length} of ${page.total} notes',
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
                      contentPadding: const EdgeInsets.only(left: 8, right: 2),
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
                        key: Key('noteDelete:${note.id}'),
                        tooltip: ru ? 'Удалить заметку' : 'Delete note',
                        icon: const FamiliarIcon(
                          FamiliarGlyph.deleteOutline,
                          size: 20,
                        ),
                        onPressed: () => _delete(note),
                      ),
                      onTap: () => _openEditor(note),
                    ),
                  ),
                ),
              if (page.hasMore)
                FamiliarOutlinedButton(
                  key: const Key('notesMore'),
                  onPressed: () => context.read<QuickNotesBloc>().add(
                    QuickNotesMore(widget.scope),
                  ),
                  child: Text(ru ? 'Показать ещё' : 'Show more'),
                ),
            ],
          ],
        );
      },
    );
  }
}
