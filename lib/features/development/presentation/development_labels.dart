import 'package:flutter/material.dart';
import '../domain/development.dart';

String devText(BuildContext context, String en, String ru) =>
    Localizations.localeOf(context).languageCode == 'ru' ? ru : en;
String skillsHeading(BuildContext context) =>
    devText(context, 'Skills', 'Скиллы');
String trainingHeading(BuildContext context) =>
    devText(context, 'Training', 'Обучение');
String developmentDemo(BuildContext context) => devText(
  context,
  'Local demo • No real skill execution, learning or Core connection.',
  'Локальное демо • Без реального выполнения скиллов, обучения или связи с ядром.',
);
String skillStatus(BuildContext context, SkillStatus status) =>
    switch (status) {
      SkillStatus.planned => devText(context, 'Planned', 'Запланирован'),
      SkillStatus.learning => devText(context, 'Learning', 'Изучается'),
      SkillStatus.review => devText(context, 'Review', 'На проверке'),
      SkillStatus.approved => devText(
        context,
        'Approved locally',
        'Подтверждён локально',
      ),
      SkillStatus.disabled => devText(context, 'Disabled', 'Отключён'),
    };
String versionReview(BuildContext context, SkillVersionReview review) =>
    switch (review) {
      SkillVersionReview.draft => devText(context, 'Draft', 'Черновик'),
      SkillVersionReview.pending => devText(
        context,
        'Pending review',
        'Ожидает проверки',
      ),
      SkillVersionReview.approved => devText(
        context,
        'Approved locally',
        'Одобрен локально',
      ),
      SkillVersionReview.rejected => devText(
        context,
        'Rejected locally',
        'Отклонён локально',
      ),
      SkillVersionReview.superseded => devText(
        context,
        'Superseded',
        'Заменён новой версией',
      ),
    };
String authorKind(BuildContext context, SkillAuthorKind kind) => switch (kind) {
  SkillAuthorKind.owner => devText(context, 'Owner (demo)', 'Владелец (демо)'),
  SkillAuthorKind.eva => devText(context, 'Eva', 'Ива'),
  SkillAuthorKind.assistessa => devText(context, 'Assistessa', 'Ассистесса'),
  SkillAuthorKind.other => devText(context, 'Other', 'Другой автор'),
};
String authorLabel(BuildContext context, SkillAuthor author) =>
    author.kind == SkillAuthorKind.other
    ? author.otherName ?? authorKind(context, author.kind)
    : authorKind(context, author.kind);
String trainingStatus(BuildContext context, TrainingStatus status) =>
    switch (status) {
      TrainingStatus.planned => devText(context, 'Planned', 'Запланировано'),
      TrainingStatus.inProgress => devText(context, 'In progress', 'В работе'),
      TrainingStatus.paused => devText(context, 'Paused', 'На паузе'),
      TrainingStatus.review => devText(context, 'Review', 'На проверке'),
      TrainingStatus.completed => devText(context, 'Completed', 'Завершено'),
    };
String trainingChange(BuildContext context, TrainingChange change) =>
    switch (change) {
      TrainingChange.created => devText(
        context,
        'Created locally',
        'Создано локально',
      ),
      TrainingChange.edited => devText(
        context,
        'Edited locally',
        'Изменено локально',
      ),
      TrainingChange.started => devText(
        context,
        'Started locally',
        'Запущено локально',
      ),
      TrainingChange.paused => devText(
        context,
        'Paused locally',
        'Приостановлено локально',
      ),
      TrainingChange.resumed => devText(
        context,
        'Resumed locally',
        'Возобновлено локально',
      ),
      TrainingChange.submitted => devText(
        context,
        'Submitted for local review',
        'Передано на локальную проверку',
      ),
      TrainingChange.returned => devText(
        context,
        'Returned for revision',
        'Возвращено на доработку',
      ),
      TrainingChange.completed => devText(
        context,
        'Completed locally',
        'Завершено локально',
      ),
    };
String devDate(BuildContext context, DateTime at) =>
    MaterialLocalizations.of(context).formatCompactDate(at);
