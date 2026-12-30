import 'package:flutter/material.dart';
import '../domain/memory.dart';

String memoryText(BuildContext context, String en, String ru) =>
    Localizations.localeOf(context).languageCode == 'ru' ? ru : en;
String memoryHeading(BuildContext context) =>
    memoryText(context, 'Memory and development', 'Память и развитие');
String memoryDemo(BuildContext context) => memoryText(
  context,
  'Local demo • Synthetic facts; no real memory or model is connected.',
  'Локальное демо • Условные факты; реальная память и модель не подключены.',
);
String memoryOrigin(BuildContext context, MemoryOrigin origin) =>
    switch (origin) {
      MemoryOrigin.active => memoryText(
        context,
        'Active • explicit request',
        'Активная • явная просьба',
      ),
      MemoryOrigin.passive => memoryText(
        context,
        'Passive • inference',
        'Пассивная • вывод',
      ),
    };
String memoryReview(BuildContext context, MemoryReview review) =>
    switch (review) {
      MemoryReview.unreviewed => memoryText(
        context,
        'Not reviewed',
        'Не проверено',
      ),
      MemoryReview.confirmed => memoryText(
        context,
        'Confirmed locally',
        'Подтверждено локально',
      ),
      MemoryReview.corrected => memoryText(
        context,
        'Corrected locally',
        'Исправлено локально',
      ),
    };
String memoryGroup(BuildContext context, MemoryGroup group) => switch (group) {
  MemoryGroup.workshop => memoryText(context, 'Workshop', 'Мастерская'),
  MemoryGroup.garden => memoryText(context, 'Garden', 'Сад'),
  MemoryGroup.study => memoryText(context, 'Study', 'Учёба'),
  MemoryGroup.archive => memoryText(context, 'Archive', 'Архив'),
};
String memorySource(BuildContext context, MemorySource source) =>
    switch (source) {
      MemorySource.explicitDemoRequest => memoryText(
        context,
        'Example explicit request',
        'Пример явной просьбы',
      ),
      MemorySource.demoInference => memoryText(
        context,
        'Example inferred fact',
        'Пример выведенного факта',
      ),
    };
String memoryRelation(
  BuildContext context,
  MemoryRelation relation,
) => switch (relation) {
  MemoryRelation.related => memoryText(context, 'Related', 'Связано'),
  MemoryRelation.supports => memoryText(context, 'Supports', 'Поддерживает'),
  MemoryRelation.sameTopic => memoryText(context, 'Same topic', 'Общая тема'),
};
String memoryDate(BuildContext context, DateTime at) =>
    MaterialLocalizations.of(context).formatCompactDate(at);
String graphHeading(BuildContext context) =>
    memoryText(context, 'Knowledge graph', 'Граф знаний');
String memoryCounts(BuildContext context, MemorySummary summary) => memoryText(
  context,
  '${summary.groups} groups · ${summary.records} facts · ${summary.edges} links',
  '${summary.groups} групп · ${summary.records} фактов · ${summary.edges} связей',
);
