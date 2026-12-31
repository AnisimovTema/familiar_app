import 'package:familiar/shared/presentation/familiar_icon.dart';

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

FamiliarGlyph feedIcon(FeedStatus status) => switch (status) {
  FeedStatus.needsAttention => FamiliarGlyph.notificationsActiveOutlined,
  FeedStatus.planned => FamiliarGlyph.eventAvailableOutlined,
  FeedStatus.completed => FamiliarGlyph.checkCircleOutline,
  FeedStatus.information => FamiliarGlyph.autoAwesomeOutlined,
};

String quickWidgetLabel(QuickWidgetKind kind, bool ru) => switch (kind) {
  QuickWidgetKind.timer => ru ? 'Таймер' : 'Timer',
  QuickWidgetKind.stopwatch => ru ? 'Секундомер' : 'Stopwatch',
  QuickWidgetKind.weather => ru ? 'Погода' : 'Weather',
  QuickWidgetKind.chat => ru ? 'Быстрый чат' : 'Quick chat',
};

FamiliarGlyph quickWidgetIcon(QuickWidgetKind kind) => switch (kind) {
  QuickWidgetKind.timer => FamiliarGlyph.timerOutlined,
  QuickWidgetKind.stopwatch => FamiliarGlyph.avTimer,
  QuickWidgetKind.weather => FamiliarGlyph.wbSunnyOutlined,
  QuickWidgetKind.chat => FamiliarGlyph.chatBubbleOutline,
};
