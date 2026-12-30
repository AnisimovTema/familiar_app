import 'package:flutter/material.dart';

import '../domain/home_feed.dart';

String feedGroupLabel(FeedGroup group, bool ru) => switch (group) {
  FeedGroup.attention => ru ? 'Требует внимания' : 'Needs attention',
  FeedGroup.today => ru ? 'Сегодня' : 'Today',
  FeedGroup.yesterday => ru ? 'Вчера' : 'Yesterday',
  FeedGroup.recent => ru ? 'Недавние' : 'Recent',
};

String feedSourceLabel(FeedSource source, bool ru) => switch (source) {
  FeedSource.assistant => ru ? 'Ассистесса' : 'Assistant',
  FeedSource.organizer => ru ? 'Органайзер' : 'Organizer',
  FeedSource.calendar => ru ? 'Календарь' : 'Calendar',
  FeedSource.system => ru ? 'Система' : 'System',
};

String feedStatusLabel(FeedStatus status, bool ru) => switch (status) {
  FeedStatus.needsAttention => ru ? 'Нужна проверка' : 'Review pending',
  FeedStatus.planned => ru ? 'Запланировано' : 'Planned',
  FeedStatus.completed => ru ? 'Завершено' : 'Completed',
  FeedStatus.information => ru ? 'Информация' : 'Information',
};

IconData feedIcon(FeedStatus status) => switch (status) {
  FeedStatus.needsAttention => Icons.notifications_active_outlined,
  FeedStatus.planned => Icons.event_available_outlined,
  FeedStatus.completed => Icons.check_circle_outline,
  FeedStatus.information => Icons.auto_awesome_outlined,
};

String quickWidgetLabel(QuickWidgetKind kind, bool ru) => switch (kind) {
  QuickWidgetKind.timer => ru ? 'Таймер' : 'Timer',
  QuickWidgetKind.stopwatch => ru ? 'Секундомер' : 'Stopwatch',
  QuickWidgetKind.weather => ru ? 'Погода' : 'Weather',
  QuickWidgetKind.chat => ru ? 'Быстрый чат' : 'Quick chat',
};

IconData quickWidgetIcon(QuickWidgetKind kind) => switch (kind) {
  QuickWidgetKind.timer => Icons.timer_outlined,
  QuickWidgetKind.stopwatch => Icons.av_timer,
  QuickWidgetKind.weather => Icons.wb_sunny_outlined,
  QuickWidgetKind.chat => Icons.chat_bubble_outline,
};
