import '../domain/home_feed.dart';

/// Synthetic data generated relative to the selected local day. No location,
/// user history, notification delivery, or server calls.
class DemoHomeFeedRepository implements HomeFeedRepository {
  @override
  Future<FeedPage> loadPage({
    required FeedGroup group,
    required DateTime anchor,
    required int limit,
    String? cursor,
  }) async {
    if (limit < 1 || limit > 20) throw ArgumentError('Invalid page limit');
    final start = cursor == null ? 0 : int.tryParse(cursor);
    if (start == null || start < 0) throw ArgumentError('Invalid cursor');
    final matches =
        _fixtures(
            anchor,
          ).where((item) => classifyFeedItem(item, anchor) == group).toList()
          ..sort(compareFeedItems);
    if (start >= matches.length) {
      return FeedPage(group: group, items: const [], nextCursor: null);
    }
    final page = matches.skip(start).take(limit).toList();
    final next = start + page.length;
    return FeedPage(
      group: group,
      items: page,
      nextCursor: next < matches.length ? '$next' : null,
    );
  }

  List<FeedItem> _fixtures(DateTime anchor) {
    final local = anchor.toLocal();
    DateTime at(int offset, int hour, [int minute = 0]) =>
        DateTime(local.year, local.month, local.day + offset, hour, minute);
    return [
      FeedItem(
        id: 'demo-attention-proposal',
        occurredAt: at(0, 9),
        source: FeedSource.assistant,
        status: FeedStatus.needsAttention,
        title: 'Preview an assistant proposal',
        titleRu: 'Посмотреть пример предложения',
        description: 'Open the demo chat to try approval and rejection.',
        descriptionRu:
            'Откройте демо-чат, чтобы попробовать подтверждение и отказ.',
        action: FeedAction.openChat,
      ),
      FeedItem(
        id: 'demo-attention-reminder',
        occurredAt: at(-3, 10),
        source: FeedSource.organizer,
        status: FeedStatus.needsAttention,
        title: 'Sample reminder awaiting review',
        titleRu: 'Пример напоминания требует внимания',
        description: 'Preview only. No notification was scheduled or sent.',
        descriptionRu:
            'Только пример. Уведомление не запланировано и не отправлено.',
      ),
      FeedItem(
        id: 'demo-today-summary',
        occurredAt: at(0, 8, 30),
        source: FeedSource.assistant,
        status: FeedStatus.information,
        title: 'Daily overview · sample',
        titleRu: 'Утренняя сводка · пример',
        description: 'A sample summary of what may be relevant today.',
        descriptionRu: 'Пример сводки того, что может быть актуально сегодня.',
      ),
      FeedItem(
        id: 'demo-today-task',
        occurredAt: at(0, 8),
        source: FeedSource.organizer,
        status: FeedStatus.planned,
        title: 'Example task',
        titleRu: 'Пример задачи',
        description: 'No task was created or completed in Core.',
        descriptionRu: 'В ядре задача не создавалась и не выполнялась.',
      ),
      FeedItem(
        id: 'demo-yesterday-event',
        occurredAt: at(-1, 16),
        source: FeedSource.calendar,
        status: FeedStatus.completed,
        title: 'Example calendar entry',
        titleRu: 'Пример события',
        description: 'Synthetic completed state, not a calendar record.',
        descriptionRu: 'Демонстрационный статус, не запись календаря.',
      ),
      FeedItem(
        id: 'demo-yesterday-note',
        occurredAt: at(-1, 11),
        source: FeedSource.assistant,
        status: FeedStatus.information,
        title: 'Sample note',
        titleRu: 'Пример заметки',
        description: 'Demonstration of a knowledge item in the feed.',
        descriptionRu: 'Пример отображения записи в ленте.',
      ),
      for (var index = 0; index < 26; index++)
        FeedItem(
          id: 'demo-history-$index',
          occurredAt: at(-2 - index, 10),
          source: FeedSource.system,
          status: FeedStatus.information,
          title: 'Sample history item ${index + 1}',
          titleRu: 'Пример записи ${index + 1}',
          description: 'Fixture history for pagination. No real records.',
          descriptionRu: 'Демонстрационная история для пагинации.',
        ),
    ];
  }
}
