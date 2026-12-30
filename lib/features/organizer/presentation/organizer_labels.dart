import 'package:flutter/material.dart';
import '../domain/organizer.dart';

String orgText(BuildContext context, String en, String ru) =>
    Localizations.localeOf(context).languageCode == 'ru' ? ru : en;

String orgKind(BuildContext context, OrganizerKind kind) => switch (kind) {
  OrganizerKind.goal => orgText(context, 'Goal', 'Цель'),
  OrganizerKind.personalTask => orgText(
    context,
    'Personal task',
    'Личная задача',
  ),
  OrganizerKind.assignment => orgText(context, 'Assignment', 'Поручение'),
};
String orgGroup(BuildContext context, OrganizerKind kind) => switch (kind) {
  OrganizerKind.goal => orgText(context, 'Goals', 'Цели'),
  OrganizerKind.personalTask => orgText(
    context,
    'Personal tasks',
    'Личные задачи',
  ),
  OrganizerKind.assignment => orgText(
    context,
    'Assistessa assignments',
    'Поручения Ассистессы',
  ),
};
String orgDescription(BuildContext context, OrganizerKind kind) =>
    switch (kind) {
      OrganizerKind.goal => orgText(
        context,
        'Complex assignments with steps',
        'Сложные поручения с этапами',
      ),
      OrganizerKind.personalTask => orgText(
        context,
        'Your own things to do',
        'Твои собственные дела',
      ),
      OrganizerKind.assignment => orgText(
        context,
        'Work assigned to Assistessa',
        'Дела, порученные Ассистессе',
      ),
    };
String orgStatus(BuildContext context, OrganizerStatus status) =>
    switch (status) {
      OrganizerStatus.planned => orgText(context, 'Planned', 'Запланировано'),
      OrganizerStatus.inProgress => orgText(context, 'In progress', 'В работе'),
      OrganizerStatus.done => orgText(context, 'Done', 'Завершено'),
    };
String orgPriority(BuildContext context, OrganizerPriority p) => switch (p) {
  OrganizerPriority.low => orgText(context, 'Low priority', 'Низкий приоритет'),
  OrganizerPriority.normal => orgText(
    context,
    'Normal priority',
    'Обычный приоритет',
  ),
  OrganizerPriority.high => orgText(
    context,
    'High priority',
    'Высокий приоритет',
  ),
};
String orgChange(BuildContext context, OrganizerChange change) =>
    switch (change) {
      OrganizerChange.created => orgText(
        context,
        'Created locally',
        'Создано локально',
      ),
      OrganizerChange.edited => orgText(
        context,
        'Edited locally',
        'Изменено локально',
      ),
      OrganizerChange.statusChanged => orgText(
        context,
        'Status changed locally',
        'Статус изменён локально',
      ),
      OrganizerChange.stepChanged => orgText(
        context,
        'Step changed locally',
        'Этап изменён локально',
      ),
    };
String orgDate(BuildContext context, DateTime value) =>
    MaterialLocalizations.of(context).formatCompactDate(value);
String orgHeading(BuildContext context) => orgText(
  context,
  'Goals, tasks and assignments',
  'Цели, задачи и поручения',
);
String orgDemo(BuildContext context) => orgText(
  context,
  'Local demo • No connection to Core; no real assignments are sent.',
  'Локальное демо • Без связи с ядром; реальные поручения не отправляются.',
);
