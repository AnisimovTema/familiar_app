enum FeedGroup { attention, today, yesterday, recent }

enum FeedSource { assistant, organizer, calendar, system }

enum FeedStatus { needsAttention, planned, completed, information }

enum FeedAction { detail, openChat }

enum QuickWidgetKind { timer, stopwatch, weather, chat }

/// Sample entries have optional localized text; a real repository may supply
/// server-localized content. Status and source are independent of text.
class FeedItem {
  const FeedItem({
    required this.id,
    required this.occurredAt,
    required this.source,
    required this.status,
    required this.title,
    required this.description,
    this.titleRu,
    this.descriptionRu,
    this.action = FeedAction.detail,
  });

  final String id;
  final DateTime occurredAt;
  final FeedSource source;
  final FeedStatus status;
  final String title;
  final String description;
  final String? titleRu;
  final String? descriptionRu;
  final FeedAction action;

  String localizedTitle(bool ru) => ru ? titleRu ?? title : title;
  String localizedDescription(bool ru) =>
      ru ? descriptionRu ?? description : description;
}

/// Local calendar day rather than elapsed 24-hour windows. Attention takes
/// precedence, and undated future sections are not silently mixed in.
FeedGroup? classifyFeedItem(FeedItem item, DateTime anchor) {
  if (item.status == FeedStatus.needsAttention) return FeedGroup.attention;
  final date = item.occurredAt.toLocal();
  final today = anchor.toLocal();
  final day = DateTime(date.year, date.month, date.day);
  final anchorDay = DateTime(today.year, today.month, today.day);
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  if (day.isAfter(anchorDay)) return null;
  if (day == anchorDay) return FeedGroup.today;
  if (day == yesterday) return FeedGroup.yesterday;
  return FeedGroup.recent;
}

/// Stable descending chronology, deterministic tie break on opaque id.
int compareFeedItems(FeedItem first, FeedItem second) {
  final date = second.occurredAt.compareTo(first.occurredAt);
  return date == 0 ? first.id.compareTo(second.id) : date;
}

class FeedPage {
  FeedPage({
    required this.group,
    required List<FeedItem> items,
    required this.nextCursor,
  }) : items = List.unmodifiable(items);
  final FeedGroup group;
  final List<FeedItem> items;
  final String? nextCursor;
}

abstract interface class HomeFeedRepository {
  Future<FeedPage> loadPage({
    required FeedGroup group,
    required DateTime anchor,
    required int limit,
    String? cursor,
  });
}
