import 'package:familiar/shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_progress.dart';
import '../../../shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/glass_panel.dart';
import '../domain/home_feed.dart';
import 'home_bloc.dart';
import 'home_labels.dart';
import 'home_quick_widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({required this.onOpenChat, super.key});
  final VoidCallback onOpenChat;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final theme = Theme.of(context);
    return BlocBuilder<HomeBloc, HomeState>(
      builder: (context, state) => LayoutBuilder(
        builder: (context, constraints) {
          final margin = constraints.maxWidth >= 700 ? 24.0 : 16.0;
          return ListView(
            key: const PageStorageKey('homeFeed'),
            padding: EdgeInsets.fromLTRB(margin, 12, margin, 16),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                ru ? 'Всё актуальное' : 'Overview',
                                style: theme.textTheme.headlineSmall,
                              ),
                            ),
                          ),
                          FamiliarIconButton(
                            key: const Key('homeRefresh'),
                            tooltip: ru ? 'Обновить ленту' : 'Refresh feed',
                            onPressed: () => context.read<HomeBloc>().add(
                              const HomeRefreshRequested(),
                            ),
                            icon: const FamiliarIcon(FamiliarGlyph.refresh),
                          ),
                        ],
                      ),
                      Text(
                        ru
                            ? 'Демо-лента · без подключения к ядру'
                            : 'Demo feed · not connected to Core',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      // Attention comes first, independent of widget layout.
                      _FeedGroupPanel(
                        group: FeedGroup.attention,
                        state: state.groups[FeedGroup.attention]!,
                        onOpenChat: onOpenChat,
                      ),
                      const SizedBox(height: 16),
                      HomeQuickWidgets(
                        widgets: state.widgets,
                        onOpenChat: onOpenChat,
                      ),
                      const SizedBox(height: 16),
                      for (final group in FeedGroup.values.where(
                        (g) => g != FeedGroup.attention,
                      )) ...[
                        _FeedGroupPanel(
                          group: group,
                          state: state.groups[group]!,
                          onOpenChat: onOpenChat,
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FeedGroupPanel extends StatelessWidget {
  const _FeedGroupPanel({
    required this.group,
    required this.state,
    required this.onOpenChat,
  });
  final FeedGroup group;
  final FeedGroupState state;
  final VoidCallback onOpenChat;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final theme = Theme.of(context);
    final bloc = context.read<HomeBloc>();
    final requiredAttention = group == FeedGroup.attention;
    // The mandatory group stays expanded even if a future state is malformed.
    final expanded = requiredAttention || state.expanded;
    final label = feedGroupLabel(group, ru);
    final heading = Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          if (requiredAttention) ...[
            FamiliarIcon(
              FamiliarGlyph.notificationsActiveOutlined,
              color: theme.colorScheme.primary,
              size: 22,
            ),
            const SizedBox(width: 8),
          ],
          Expanded(child: Text(label, style: theme.textTheme.titleMedium)),
          if (state.loaded)
            Text('${state.items.length}', style: theme.textTheme.labelMedium),
          if (!requiredAttention) ...[
            const SizedBox(width: 8),
            FamiliarIcon(
              expanded ? FamiliarGlyph.expandLess : FamiliarGlyph.expandMore,
            ),
          ],
        ],
      ),
    );
    return GlassPanel(
      key: Key('feedGroup:${group.name}'),
      padding: EdgeInsets.zero,
      radius: requiredAttention ? 22 : 16,
      shadow: requiredAttention,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (requiredAttention)
            Semantics(header: true, child: heading)
          else
            Semantics(
              header: true,
              button: true,
              expanded: expanded,
              child: FamiliarTap(
                key: Key('feedToggle:${group.name}'),
                onTap: () => bloc.add(HomeGroupToggled(group)),
                child: heading,
              ),
            ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < state.items.length; index++) ...[
                    if (index > 0)
                      const Divider(height: 1, indent: 14, endIndent: 14),
                    _FeedRow(
                      key: Key('feedItem:${state.items[index].id}'),
                      item: state.items[index],
                      onOpenChat: onOpenChat,
                    ),
                  ],
                  if (state.loaded && state.items.isEmpty && !state.error)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        ru
                            ? 'Нет демо-записей в этом разделе.'
                            : 'No demo entries in this section.',
                      ),
                    ),
                  if (state.loading)
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: FamiliarLinearProgress(),
                    ),
                  if (state.error) ...[
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        ru
                            ? 'Не удалось загрузить раздел.'
                            : 'Could not load this section.',
                      ),
                    ),
                    FamiliarTextButton(
                      key: Key('feedRetry:${group.name}'),
                      onPressed: () => bloc.add(HomeGroupRetryRequested(group)),
                      child: Text(ru ? 'Повторить' : 'Retry'),
                    ),
                  ],
                  if (state.loaded &&
                      state.nextCursor != null &&
                      !state.loading &&
                      !state.error)
                    FamiliarTextButton(
                      key: Key('feedMore:${group.name}'),
                      onPressed: () => bloc.add(HomeMoreRequested(group)),
                      child: Text(
                        ru ? 'Показать больше · $label' : 'Show more · $label',
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _FeedRow extends StatelessWidget {
  const _FeedRow({required this.item, required this.onOpenChat, super.key});
  final FeedItem item;
  final VoidCallback onOpenChat;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final theme = Theme.of(context);
    return FamiliarTap(
      borderRadius: BorderRadius.circular(12),
      onTap: item.action == FeedAction.openChat
          ? onOpenChat
          : () => showModalBottomSheet<void>(
              context: context,
              useSafeArea: true,
              builder: (_) => _FeedDetail(item: item),
            ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FamiliarIcon(
              feedIcon(item.status),
              size: 22,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.localizedTitle(ru),
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.localizedDescription(ru),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  _FeedMetadata(item: item),
                ],
              ),
            ),
            const SizedBox(width: 4),
            FamiliarIcon(
              item.action == FeedAction.openChat
                  ? FamiliarGlyph.chatBubbleOutline
                  : FamiliarGlyph.chevronRight,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedMetadata extends StatelessWidget {
  const _FeedMetadata({required this.item});
  final FeedItem item;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final theme = Theme.of(context);
    final local = item.occurredAt.toLocal();
    final localization = MaterialLocalizations.of(context);
    final date = localization.formatShortDate(local);
    final time = localization.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        Text('$date $time', style: theme.textTheme.bodySmall),
        Text(
          feedSourceLabel(item.source, ru),
          style: theme.textTheme.bodySmall,
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.secondaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: Text(
              feedStatusLabel(item.status, ru),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FeedDetail extends StatelessWidget {
  const _FeedDetail({required this.item});
  final FeedItem item;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              ru ? 'ДЕМО · ПОДРОБНОСТИ' : 'DEMO · DETAILS',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            const SizedBox(height: 8),
            Text(
              item.localizedTitle(ru),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(item.localizedDescription(ru)),
            const SizedBox(height: 12),
            _FeedMetadata(item: item),
            const SizedBox(height: 12),
            FamiliarTextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(ru ? 'Закрыть' : 'Close'),
            ),
          ],
        ),
      ),
    );
  }
}
