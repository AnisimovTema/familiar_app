import 'package:familiar/shared/presentation/familiar_icon.dart';

import '../../../shared/presentation/familiar_progress.dart';
import '../../../shared/presentation/familiar_controls.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/familiar_editorial.dart';
import '../domain/home_feed.dart';
import 'home_bloc.dart';
import 'home_labels.dart';
import 'home_quick_widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    required this.onOpenChat,
    this.onOpenOrganizer,
    this.activeChatTitle,
    this.activeProjectTitle,
    super.key,
  });
  final VoidCallback onOpenChat;
  final VoidCallback? onOpenOrganizer;
  final String? activeChatTitle, activeProjectTitle;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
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
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        MaterialLocalizations.of(context)
                            .formatFullDate(state.anchor.toLocal()),
                        key: const Key('homeLocalDate'),
                        style: FamiliarEditorialType.meta(context),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                ru ? 'Всё актуальное' : 'Overview',
                                style: FamiliarEditorialType.page(context),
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
                        style: FamiliarEditorialType.secondary(context),
                      ),
                      const SizedBox(height: 12),
                      // Attention comes first, independent of widget layout.
                      _FeedGroupPanel(
                        group: FeedGroup.attention,
                        state: state.groups[FeedGroup.attention]!,
                        onOpenChat: onOpenChat,
                      ),
                      if (activeChatTitle != null ||
                          onOpenOrganizer != null) ...[
                        const SizedBox(height: 12),
                        _DailyDestinations(
                          chatTitle: activeChatTitle,
                          projectTitle: activeProjectTitle,
                          onOpenChat: onOpenChat,
                          onOpenOrganizer: onOpenOrganizer,
                        ),
                      ],
                      const SizedBox(height: 16),
                      _FeedGroupPanel(
                        group: FeedGroup.today,
                        state: state.groups[FeedGroup.today]!,
                        onOpenChat: onOpenChat,
                      ),
                      const SizedBox(height: 20),
                      HomeQuickWidgets(
                        widgets: state.widgets,
                        onOpenChat: onOpenChat,
                      ),
                      const SizedBox(height: 24),
                      for (final group in [
                        FeedGroup.yesterday,
                        FeedGroup.recent,
                      ]) ...[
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

/// The two real destinations are always separate from configurable previews.
/// They open the same existing routes, never manufacture a task or send text.
class _DailyDestinations extends StatelessWidget {
  const _DailyDestinations({
    required this.chatTitle,
    required this.projectTitle,
    required this.onOpenChat,
    required this.onOpenOrganizer,
  });
  final String? chatTitle, projectTitle;
  final VoidCallback onOpenChat;
  final VoidCallback? onOpenOrganizer;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final palette = FamiliarEditorialTheme.of(context);
    final actions = [
      if (chatTitle != null)
        _DailyDestination(
          key: const Key('homeContinueChat'),
          title: ru ? 'Продолжить' : 'Continue chat',
          detail: projectTitle == null
              ? chatTitle!
              : '$projectTitle · $chatTitle',
          icon: FamiliarGlyph.chatBubbleOutline,
          fill: palette.selection,
          onTap: onOpenChat,
        ),
      if (onOpenOrganizer != null)
        _DailyDestination(
          key: const Key('homeOpenOrganizer'),
          title: ru ? 'Задачи и поручения' : 'Tasks & assignments',
          icon: FamiliarGlyph.checklistRtl,
          onTap: onOpenOrganizer!,
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            constraints.maxWidth < 350 ||
            MediaQuery.textScalerOf(context).scale(14) > 18;
        return stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < actions.length; index++) ...[
                    if (index > 0) const SizedBox(height: 8),
                    actions[index],
                  ],
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  for (var index = 0; index < actions.length; index++) ...[
                    if (index > 0) const SizedBox(width: 8),
                    Expanded(child: actions[index]),
                  ],
                ],
              );
      },
    );
  }
}

class _DailyDestination extends StatelessWidget {
  const _DailyDestination({
    required this.title,
    required this.icon,
    required this.onTap,
    this.detail,
    this.fill = Colors.transparent,
    super.key,
  });
  final String title;
  final String? detail;
  final FamiliarGlyph icon;
  final VoidCallback onTap;
  final Color fill;

  @override
  Widget build(BuildContext context) {
    final palette = FamiliarEditorialTheme.of(context);
    return FamiliarPressable(
      fill: fill,
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onPressed: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Row(
        children: [
          FamiliarIcon(icon, size: 20, color: palette.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: FamiliarEditorialType.item(context)),
                if (detail != null) ...[
                  const SizedBox(height: 2),
                  Text(detail!, style: FamiliarEditorialType.meta(context)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 4),
          FamiliarIcon(
            FamiliarGlyph.chevronRight,
            size: 16,
            color: palette.secondary,
          ),
        ],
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
      padding: EdgeInsets.symmetric(
        horizontal: requiredAttention ? 12 : 0,
        vertical: 8,
      ),
      child: Row(
        children: [
          if (requiredAttention) ...[
            FamiliarIcon(
              FamiliarGlyph.notificationsActiveOutlined,
              color: theme.colorScheme.primary,
              size: 18,
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(label, style: FamiliarEditorialType.section(context)),
          ),
          if (state.loaded)
            Text(
              '${state.items.length}',
              style: FamiliarEditorialType.meta(context),
            ),
          if (!requiredAttention) ...[
            const SizedBox(width: 8),
            FamiliarIcon(
              expanded ? FamiliarGlyph.expandLess : FamiliarGlyph.expandMore,
            ),
          ],
        ],
      ),
    );
    final content = Column(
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
            padding: EdgeInsets.fromLTRB(
              requiredAttention ? 4 : 0,
              0,
              requiredAttention ? 4 : 0,
              requiredAttention ? 4 : 0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < state.items.length; index++) ...[
                  if (index > 0) const FamiliarEditorialDivider(),
                  _FeedRow(
                    key: Key('feedItem:${state.items[index].id}'),
                    item: state.items[index],
                    attention: requiredAttention,
                    group: group,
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
    );
    return requiredAttention
        ? FamiliarEditorialSurface(
            key: Key('feedGroup:${group.name}'),
            padding: const EdgeInsets.all(8),
            child: content,
          )
        : KeyedSubtree(key: Key('feedGroup:${group.name}'), child: content);
  }
}

class _FeedRow extends StatelessWidget {
  const _FeedRow({
    required this.item,
    required this.onOpenChat,
    this.attention = false,
    required this.group,
    super.key,
  });
  final FeedItem item;
  final bool attention;
  final FeedGroup group;
  final VoidCallback onOpenChat;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    // The BLoC validates the group's classification; additionally retain a
    // visible per-row status if a future projection ever supplies a mixed row.
    final redundantAttention =
        attention && item.status == FeedStatus.needsAttention;
    return Semantics(
      label: redundantAttention ? feedStatusLabel(item.status, ru) : null,
      child: FamiliarTap(
        borderRadius: BorderRadius.circular(12),
        onTap: item.action == FeedAction.openChat
            ? onOpenChat
            : () => showModalBottomSheet<void>(
                context: context,
                useSafeArea: true,
                builder: (_) => _FeedDetail(item: item),
              ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 8,
            vertical: attention ? 8 : 10,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!redundantAttention) ...[
                FamiliarIcon(
                  feedIcon(item.status),
                  size: 20,
                  color: FamiliarEditorialTheme.of(context).accent,
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.localizedTitle(ru),
                      style: FamiliarEditorialType.item(context)
                          .copyWith(fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.localizedDescription(ru),
                      style: FamiliarEditorialType.secondary(context),
                      maxLines: attention ? null : 2,
                      overflow: attention ? null : TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    _FeedMetadata(
                      item: item,
                      group: group,
                      showStatus: !redundantAttention,
                    ),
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
      ),
    );
  }
}

class _FeedMetadata extends StatelessWidget {
  const _FeedMetadata({required this.item, this.group, this.showStatus = true});
  final FeedItem item;
  final bool showStatus;
  final FeedGroup? group;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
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
        Text(
          '${group == FeedGroup.today || group == FeedGroup.yesterday ? time : '$date $time'} · ${feedSourceLabel(item.source, ru)}',
          style: FamiliarEditorialType.meta(context),
        ),
        if (showStatus)
          DecoratedBox(
            decoration: BoxDecoration(
              color: FamiliarEditorialTheme.of(context).selection,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              child: Text(
                feedStatusLabel(item.status, ru),
                style: FamiliarEditorialType.meta(context).copyWith(
                  color: FamiliarEditorialTheme.of(context).primary,
                  fontWeight: FontWeight.w500,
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
