import 'package:familiar/shared/presentation/familiar_icon.dart';

import '../../../shared/presentation/familiar_controls.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/glass_panel.dart';
import '../../../shared/presentation/familiar_editorial.dart';
import '../domain/home_feed.dart';
import 'home_bloc.dart';
import 'home_labels.dart';

class HomeQuickWidgets extends StatelessWidget {
  const HomeQuickWidgets({
    required this.widgets,
    required this.onOpenChat,
    super.key,
  });
  final List<QuickWidgetKind> widgets;
  final VoidCallback onOpenChat;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final heading = Text(
              ru ? 'Быстрые действия' : 'Quick actions',
              style: FamiliarEditorialType.section(context),
            );
            final edit = FamiliarTextButton.icon(
              key: const Key('quickEdit'),
              onPressed: () {
                final bloc = context.read<HomeBloc>();
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (_) => BlocProvider.value(
                    value: bloc,
                    child: const _QuickWidgetEditor(),
                  ),
                );
              },
              icon: const FamiliarIcon(FamiliarGlyph.tune, size: 18),
              label: Text(ru ? 'Настроить' : 'Customize'),
            );
            if (constraints.maxWidth < 360 &&
                MediaQuery.textScalerOf(context).scale(14) > 20) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [heading, edit],
              );
            }
            return Row(
              children: [
                Expanded(child: heading),
                edit,
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        if (widgets.isEmpty)
          GlassPanel(
            child: Text(
              ru ? 'Добавьте быстрые виджеты.' : 'Add quick widgets.',
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final compactText =
                  MediaQuery.textScalerOf(context).scale(14) <= 18;
              final columns = width >= 640 && compactText
                  ? 4
                  : width >= 350 && compactText
                  ? 2
                  : 1;
              const gap = 8.0;
              final cardWidth = (width - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final widget in widgets)
                    SizedBox(
                      key: Key('quickWidget:${widget.name}'),
                      width: cardWidth,
                      child: _QuickCard(kind: widget, onOpenChat: onOpenChat),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _QuickCard extends StatelessWidget {
  const _QuickCard({required this.kind, required this.onOpenChat});
  final QuickWidgetKind kind;
  final VoidCallback onOpenChat;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final theme = Theme.of(context);
    final value = switch (kind) {
      QuickWidgetKind.timer => '05:00',
      QuickWidgetKind.stopwatch => '00:00',
      QuickWidgetKind.weather => '+12°',
      QuickWidgetKind.chat => ru ? 'Открыть' : 'Open',
    };
    final detail = switch (kind) {
      QuickWidgetKind.timer || QuickWidgetKind.stopwatch =>
        ru ? 'Пример · не запущен' : 'Preview · not running',
      QuickWidgetKind.weather =>
        ru ? 'Пример · не прогноз' : 'Sample · not a forecast',
      QuickWidgetKind.chat => ru ? 'Демо-чат' : 'Demo chat',
    };
    return FamiliarEditorialSurface(
      padding: EdgeInsets.zero,
      radius: 18,
      child: FamiliarTap(
        borderRadius: BorderRadius.circular(16),
        onTap: kind == QuickWidgetKind.chat
            ? onOpenChat
            : () => showModalBottomSheet<void>(
                context: context,
                useSafeArea: true,
                builder: (context) => _QuickPreview(kind: kind),
              ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  FamiliarIcon(
                    quickWidgetIcon(kind),
                    color: theme.colorScheme.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      quickWidgetLabel(kind, ru),
                      style: FamiliarEditorialType.item(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                value,
                style: FamiliarEditorialType.detail(context).copyWith(
                  fontSize: 26,
                  height: 1.15,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 4),
              Text(detail, style: FamiliarEditorialType.meta(context)),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickPreview extends StatelessWidget {
  const _QuickPreview({required this.kind});
  final QuickWidgetKind kind;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final detail = switch (kind) {
      QuickWidgetKind.timer || QuickWidgetKind.stopwatch =>
        ru
            ? 'Это демонстрация виджета. Таймер не запускается, уведомления не планируются.'
            : 'Widget preview only. No timer is running and no notification is scheduled.',
      QuickWidgetKind.weather =>
        ru
            ? 'Температура вымышлена. Данные о погоде и местоположении не запрашиваются.'
            : 'Synthetic sample. No weather or location data was requested.',
      QuickWidgetKind.chat => ru ? 'Демо-чат.' : 'Demo chat.',
    };
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              quickWidgetLabel(kind, ru),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(detail),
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

class _QuickWidgetEditor extends StatelessWidget {
  const _QuickWidgetEditor();

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final bloc = context.read<HomeBloc>();
    return FractionallySizedBox(
      heightFactor: .82,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: BlocBuilder<HomeBloc, HomeState>(
              builder: (context, state) => ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    ru
                        ? 'Настройка быстрых действий'
                        : 'Customize quick actions',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    ru
                        ? 'Порядок и видимость в этой демо-сессии.'
                        : 'Order and visibility for this demo session.',
                  ),
                  const SizedBox(height: 16),
                  Text(ru ? 'На главной' : 'On home'),
                  const SizedBox(height: 8),
                  for (var index = 0; index < state.widgets.length; index++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _VisibleWidgetRow(
                        kind: state.widgets[index],
                        index: index,
                        count: state.widgets.length,
                      ),
                    ),
                  if (state.widgets.isEmpty)
                    Text(ru ? 'Нет виджетов.' : 'No widgets.'),
                  const SizedBox(height: 12),
                  Text(ru ? 'Можно добавить' : 'Available to add'),
                  const SizedBox(height: 8),
                  for (final kind in state.hiddenWidgets)
                    FamiliarTile(
                      key: Key('quickAdd:${kind.name}'),
                      leading: FamiliarIcon(quickWidgetIcon(kind)),
                      title: Text(quickWidgetLabel(kind, ru)),
                      trailing: const FamiliarIcon(
                        FamiliarGlyph.addCircleOutline,
                      ),
                      onTap: () => bloc.add(
                        QuickWidgetVisibilityChanged(kind, visible: true),
                      ),
                    ),
                  if (state.hiddenWidgets.isEmpty)
                    Text(
                      ru
                          ? 'Все виджеты добавлены.'
                          : 'All widgets are visible.',
                    ),
                  const SizedBox(height: 16),
                  FamiliarFilledButton.tonal(
                    key: const Key('quickDone'),
                    onPressed: () => Navigator.pop(context),
                    child: Text(ru ? 'Готово' : 'Done'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VisibleWidgetRow extends StatelessWidget {
  const _VisibleWidgetRow({
    required this.kind,
    required this.index,
    required this.count,
  });
  final QuickWidgetKind kind;
  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final bloc = context.read<HomeBloc>();
    final label = quickWidgetLabel(kind, ru);
    return GlassPanel(
      key: Key('quickEditor:${kind.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      shadow: false,
      child: Row(
        children: [
          FamiliarIcon(quickWidgetIcon(kind), size: 20),
          const SizedBox(width: 6),
          Expanded(child: Text(label)),
          FamiliarIconButton(
            key: Key('quickUp:${kind.name}'),
            tooltip: ru ? '$label — выше' : 'Move $label up',
            onPressed: index == 0
                ? null
                : () => bloc.add(QuickWidgetMoved(kind, QuickMove.up)),
            icon: const FamiliarIcon(FamiliarGlyph.keyboardArrowUp),
          ),
          FamiliarIconButton(
            key: Key('quickDown:${kind.name}'),
            tooltip: ru ? '$label — ниже' : 'Move $label down',
            onPressed: index == count - 1
                ? null
                : () => bloc.add(QuickWidgetMoved(kind, QuickMove.down)),
            icon: const FamiliarIcon(FamiliarGlyph.keyboardArrowDown),
          ),
          FamiliarIconButton(
            key: Key('quickHide:${kind.name}'),
            tooltip: ru ? 'Скрыть $label' : 'Hide $label',
            onPressed: () =>
                bloc.add(QuickWidgetVisibilityChanged(kind, visible: false)),
            icon: const FamiliarIcon(FamiliarGlyph.removeCircleOutline),
          ),
        ],
      ),
    );
  }
}
