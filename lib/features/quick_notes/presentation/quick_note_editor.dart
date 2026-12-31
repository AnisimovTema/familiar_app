import 'package:familiar/shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../domain/quick_notes.dart';
import 'quick_note_labels.dart';
import 'quick_notes_bloc.dart';

class QuickNoteEditor extends StatefulWidget {
  const QuickNoteEditor({
    required this.scope,
    required this.scopeLabel,
    this.note,
    this.readOnly = false,
    super.key,
  });
  final QuickNoteScope scope;
  final String scopeLabel;
  final QuickNote? note;
  final bool readOnly;
  @override
  State<QuickNoteEditor> createState() => _QuickNoteEditorState();
}

class _QuickNoteEditorState extends State<QuickNoteEditor> {
  late final TextEditingController _title, _body;
  late QuickNoteFormat _format;
  Object? _request;
  String? _error;
  bool _confirming = false;
  bool _unconfirmed = false;
  QuickNoteDraft get _draft =>
      QuickNoteDraft(title: _title.text, body: _body.text, format: _format);
  bool get _dirty =>
      _draft.title != (widget.note?.draft.title ?? '') ||
      _draft.body != (widget.note?.draft.body ?? '') ||
      _draft.format != (widget.note?.draft.format ?? QuickNoteFormat.plain);
  bool get _canSave =>
      !widget.readOnly &&
      (_dirty || widget.note == null) &&
      (_title.text.trim().isNotEmpty || _body.text.trim().isNotEmpty) &&
      _request == null;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.note?.draft.title ?? '');
    _body = TextEditingController(text: widget.note?.draft.body ?? '');
    _format = widget.note?.draft.format ?? QuickNoteFormat.plain;
    _title.addListener(_changed);
    _body.addListener(_changed);
  }

  void _changed() => setState(() => _error = null);
  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _save() {
    if (!_canSave) return;
    if (widget.note != null && widget.note!.scope != widget.scope) return;
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    final request = Object();
    setState(() {
      _request = request;
      _error = null;
    });
    context.read<QuickNotesBloc>().add(
      QuickNoteSaved(
        widget.scope,
        request: request,
        draft: _draft,
        id: widget.note?.id,
        expectedRevision: widget.note?.revision,
      ),
    );
  }

  Future<void> _discard() async {
    if (_confirming || (_request != null && !_unconfirmed)) return;
    if (_unconfirmed) {
      // The session keeps the original pending command. Leaving does not
      // cancel it or mean it failed. Recovery is available from the list.
      Navigator.of(context).pop();
      return;
    }
    if (!_dirty) {
      Navigator.of(context).pop();
      return;
    }
    _confirming = true;
    final ru = notesRu(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => FamiliarDialog(
        title: Text(
          ru ? 'Не сохранять изменения?' : 'Discard unsaved changes?',
        ),
        content: Text(
          ru
              ? 'Несохранённый текст будет потерян.'
              : 'Unsaved text will be lost.',
        ),
        actions: [
          FamiliarTextButton(
            key: const Key('noteKeepEditing'),
            onPressed: () => Navigator.pop(context, false),
            child: Text(ru ? 'Продолжить' : 'Keep editing'),
          ),
          FamiliarFilledButton(
            key: const Key('noteDiscard'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(ru ? 'Не сохранять' : 'Discard'),
          ),
        ],
      ),
    );
    _confirming = false;
    if (mounted && discard == true) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ru = notesRu(context);
    final bloc = context.read<QuickNotesBloc>();
    return BlocConsumer<QuickNotesBloc, QuickNotesState>(
      listenWhen: (previous, current) =>
          (current.errors[widget.scope] == QuickNoteFailureKind.revoked &&
              previous.errors[widget.scope] != QuickNoteFailureKind.revoked) ||
          (current.result != null &&
              !identical(current.result, previous.result) &&
              current.result!.scope == widget.scope &&
              identical(current.result!.request, _request)),
      listener: (context, state) {
        if (state.errors[widget.scope] == QuickNoteFailureKind.revoked) {
          closeRevokedNotesOverlays(context, closeSelf: true);
          return;
        }
        final result = state.result!;
        if (result.succeeded) {
          Navigator.of(context).pop();
        } else {
          setState(() {
            _unconfirmed = result.unconfirmed;
            if (!_unconfirmed) _request = null;
            _error = noteFailure(result.failure, ru);
          });
        }
      },
      builder: (context, state) {
        if (state.errors[widget.scope] == QuickNoteFailureKind.revoked) {
          return const SizedBox.shrink();
        }
        return PopScope(
          canPop: !_dirty && _request == null,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _discard();
          },
          child: GlassFeaturePage(
            title: widget.note == null
                ? (ru ? 'Новая заметка' : 'New note')
                : (ru ? 'Заметка' : 'Note'),
            trailing: widget.readOnly
                ? null
                : FamiliarTextButton(
                    key: const Key('noteSave'),
                    onPressed: _canSave ? _save : null,
                    child: Text(ru ? 'Сохранить' : 'Save'),
                  ),
            children: [
              Text(
                widget.scopeLabel,
                key: const Key('noteEditorScope'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Text(
                bloc.isDemo
                    ? (ru
                          ? 'Демо · только текущий сеанс'
                          : 'Demo · current session only')
                    : (ru
                          ? 'Изолированный контур синхронизации'
                          : 'Scoped notes sync lab'),
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 8),
              GlassPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        FamiliarIcon(
                          _dirty
                              ? FamiliarGlyph.editOutlined
                              : FamiliarGlyph.checkCircleOutline,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            widget.readOnly
                                ? (ru ? 'Только чтение' : 'Read-only')
                                : _unconfirmed
                                ? (ru
                                      ? 'Результат не подтверждён'
                                      : 'Outcome unconfirmed')
                                : _request != null
                                ? (ru
                                      ? 'Ожидание подтверждения'
                                      : 'Waiting for receipt')
                                : _dirty
                                ? (ru ? 'Не сохранено' : 'Unsaved changes')
                                : (ru ? 'Без изменений' : 'No changes'),
                            key: const Key('noteDirtyState'),
                          ),
                        ),
                      ],
                    ),
                    if (widget.note != null) ...[
                      Text(
                        'v${widget.note!.revision}',
                        key: const Key('noteRevision'),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${ru ? 'Добавлено' : 'Added'}: ${noteDate(context, widget.note!.createdAt)}',
                        key: const Key('noteCreated'),
                      ),
                      Text(
                        '${ru ? 'Изменено' : 'Updated'}: ${noteDate(context, widget.note!.updatedAt)}',
                        key: const Key('noteUpdated'),
                      ),
                    ],
                    const SizedBox(height: 8),
                    FamiliarTextField(
                      key: const Key('noteTitle'),
                      controller: _title,
                      enabled: _request == null,
                      readOnly: widget.readOnly,
                      maxLength: 120,
                      decoration: InputDecoration(
                        labelText: ru
                            ? 'Заголовок (необязательно)'
                            : 'Title (optional)',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (!bloc.isDemo)
                      Text(
                        ru
                            ? 'Формат хранится как исходный текст.'
                            : 'The format is stored as literal text.',
                      ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        FamiliarChoiceChip(
                          key: const Key('noteFormatPlain'),
                          label: Text(ru ? 'Текст' : 'Text'),
                          selected: _format == QuickNoteFormat.plain,
                          onSelected:
                              widget.readOnly ||
                                  _request != null ||
                                  !bloc.isDemo
                              ? null
                              : (_) => setState(
                                  () => _format = QuickNoteFormat.plain,
                                ),
                        ),
                        FamiliarChoiceChip(
                          key: const Key('noteFormatMarkdown'),
                          label: const Text('Markdown'),
                          selected: _format == QuickNoteFormat.markdown,
                          onSelected:
                              widget.readOnly ||
                                  _request != null ||
                                  !bloc.isDemo
                              ? null
                              : (_) => setState(
                                  () => _format = QuickNoteFormat.markdown,
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    FamiliarTextField(
                      key: const Key('noteBody'),
                      controller: _body,
                      enabled: _request == null,
                      readOnly: widget.readOnly,
                      maxLength: 16000,
                      minLines: 8,
                      maxLines: 18,
                      keyboardType: TextInputType.multiline,
                      decoration: InputDecoration(
                        hintText: ru ? 'Напишите заметку…' : 'Write a note…',
                      ),
                      style: _format == QuickNoteFormat.markdown
                          ? const TextStyle(fontFamily: 'monospace')
                          : null,
                    ),
                    if (_unconfirmed) ...[
                      FamiliarTextButton(
                        key: const Key('noteRecover'),
                        onPressed: () {
                          setState(() {
                            widget.readOnly
                                ? (ru ? 'Только чтение' : 'Read-only')
                                : _unconfirmed = false;
                            _error = null;
                          });
                          bloc.add(QuickNoteRecover(widget.scope));
                        },
                        child: Text(
                          ru
                              ? 'Проверить исходную операцию'
                              : 'Recover original operation',
                        ),
                      ),
                      FamiliarTextButton(
                        key: const Key('noteLeavePending'),
                        onPressed: _discard,
                        child: Text(
                          ru ? 'Оставить до подтверждения' : 'Leave pending',
                        ),
                      ),
                    ],
                    if (_error != null)
                      Text(
                        _error!,
                        key: const Key('noteEditorError'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
