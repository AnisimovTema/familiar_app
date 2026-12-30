import 'package:flutter/material.dart';

import '../domain/quick_notes.dart';

bool notesRu(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'ru';
String noteDate(BuildContext context, DateTime date) {
  final material = MaterialLocalizations.of(context);
  final local = date.toLocal();
  return '${material.formatCompactDate(local)} · ${material.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
}

String noteFailure(QuickNoteFailureKind? failure, bool ru) => switch (failure) {
  QuickNoteFailureKind.invalidDraft =>
    ru
        ? 'Введите текст или заголовок; проверьте длину.'
        : 'Enter a title or text; check the length.',
  QuickNoteFailureKind.conflict =>
    ru
        ? 'Заметка изменилась. Откройте её заново.'
        : 'The note changed. Reopen it before editing.',
  QuickNoteFailureKind.notFound || QuickNoteFailureKind.invalidScope =>
    ru
        ? 'Заметка недоступна в этой области.'
        : 'Note unavailable in this scope.',
  _ => ru ? 'Не удалось сохранить изменение.' : 'Could not save the change.',
};
