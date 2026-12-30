import 'package:flutter/material.dart';
import '../domain/schedule.dart';

String scheduleText(BuildContext context, String en, String ru) =>
    Localizations.localeOf(context).languageCode == 'ru' ? ru : en;
String scheduleHeading(BuildContext context) =>
    scheduleText(context, 'Reminders and events', 'Напоминания и события');
String scheduleDemo(BuildContext context) => scheduleText(
  context,
  'Local demo • No notifications are scheduled and no calendar is connected.',
  'Локальное демо • Уведомления не запланированы, календарь не подключён.',
);
String scheduleKind(BuildContext context, ScheduleKind kind) => switch (kind) {
  ScheduleKind.reminder => scheduleText(context, 'Reminder', 'Напоминание'),
  ScheduleKind.event => scheduleText(context, 'Event', 'Событие'),
};
String scheduleStatus(
  BuildContext context,
  ScheduleStatus status,
) => switch (status) {
  ScheduleStatus.active => scheduleText(context, 'Active', 'Активно'),
  ScheduleStatus.completed => scheduleText(context, 'Completed', 'Завершено'),
  ScheduleStatus.dismissed => scheduleText(context, 'Dismissed', 'Отклонено'),
};
String scheduleRecurrence(
  BuildContext context,
  ScheduleRecurrence recurrence,
) => switch (recurrence) {
  ScheduleRecurrence.none => scheduleText(context, 'No repeat', 'Без повтора'),
  ScheduleRecurrence.daily => scheduleText(context, 'Daily', 'Ежедневно'),
  ScheduleRecurrence.weekly => scheduleText(context, 'Weekly', 'Еженедельно'),
  ScheduleRecurrence.monthly => scheduleText(context, 'Monthly', 'Ежемесячно'),
};
String scheduleGroupName(BuildContext context, ScheduleGroup group) =>
    switch (group) {
      ScheduleGroup.overdue => scheduleText(
        context,
        'Overdue reminders',
        'Просроченные напоминания',
      ),
      ScheduleGroup.upcoming => scheduleText(
        context,
        'Upcoming / ongoing',
        'Предстоящие / текущие',
      ),
      ScheduleGroup.recent => scheduleText(context, 'Recent', 'Недавние'),
    };
String scheduleDateFilter(BuildContext context, ScheduleDateFilter filter) =>
    switch (filter) {
      ScheduleDateFilter.all => scheduleText(context, 'All dates', 'Все даты'),
      ScheduleDateFilter.today => scheduleText(context, 'Today', 'Сегодня'),
      ScheduleDateFilter.nextSevenDays => scheduleText(
        context,
        'Next 7 days',
        'Ближайшие 7 дней',
      ),
      ScheduleDateFilter.past => scheduleText(context, 'Past', 'Прошедшие'),
    };
String scheduleDate(BuildContext context, DateTime value) {
  final localizations = MaterialLocalizations.of(context);
  return '${localizations.formatCompactDate(value)} · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(value), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}';
}
