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
  QuickNoteFailureKind.unconfirmed || QuickNoteFailureKind.invalidReceipt =>
    ru
        ? 'Результат операции не подтверждён. Проверьте исходную операцию.'
        : 'Outcome unconfirmed. Recover the original operation.',
  QuickNoteFailureKind.revoked =>
    ru ? 'Доступ к этой области отозван.' : 'Access to this scope was revoked.',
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

/// Revocation is not an ordinary back/discard action. Dismiss overlays that
/// may contain scoped text, then remove the revoked editor without asking.
void closeRevokedNotesOverlays(
  BuildContext context, {
  required bool closeSelf,
}) {
  final route = ModalRoute.of(context);
  if (route == null || !route.isActive) return;
  final navigator = Navigator.of(context);
  navigator.popUntil((candidate) => candidate == route || candidate.isFirst);
  if (closeSelf && route.isCurrent && !route.isFirst) {
    navigator.removeRoute(route);
  }
}
