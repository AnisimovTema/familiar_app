import 'package:familiar/shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../domain/memory.dart';
import '../../development/presentation/development_tiles.dart';
import 'memory_bloc.dart';
import 'memory_detail_screen.dart';
import 'memory_graph_screen.dart';
import 'memory_labels.dart';
import 'memory_navigation.dart';

void openMemoryDevelopment(BuildContext context) =>
    pushMemoryRoute(context, const MemoryDevelopmentScreen());

class MemoryDevelopmentScreen extends StatefulWidget {
  const MemoryDevelopmentScreen({super.key});
  @override
  State<MemoryDevelopmentScreen> createState() =>
      _MemoryDevelopmentScreenState();
}

class _MemoryDevelopmentScreenState extends State<MemoryDevelopmentScreen> {
  final _scroll = ScrollController();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<MemoryBloc, MemoryState>(
    builder: (context, state) => GlassFeaturePage(
      title: memoryHeading(context),
      controller: _scroll,
      trailing: FamiliarIconButton(
        key: const Key('memoryTop'),
        tooltip: memoryText(context, 'Back to top', 'Наверх'),
        icon: const FamiliarIcon(FamiliarGlyph.verticalAlignTop),
        onPressed: () {
          if (_scroll.hasClients) _scroll.jumpTo(0);
        },
      ),
      children: [
        Text(memoryDemo(context), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        GlassPanel(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: FamiliarTile(
            key: const Key('memoryGraphTile'),
            leading: const FamiliarIcon(FamiliarGlyph.hubOutlined),
            title: Text(graphHeading(context)),
            subtitle: Text(memoryCounts(context, state.summary)),
            trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
            onTap: () => openKnowledgeGraph(context),
          ),
        ),
        const SizedBox(height: 8),
        const DevelopmentTiles(),
        const SizedBox(height: 8),
        GlassPanel(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${memoryText(context, 'Memory', 'Память')} · ${state.summary.records}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      memoryText(
                        context,
                        'Newest facts first',
                        'Сначала актуальные факты',
                      ),
                    ),
                  ],
                ),
              ),
              FamiliarIconButton(
                key: const Key('memoryListToggle'),
                tooltip: state.expanded
                    ? memoryText(context, 'Collapse memory', 'Свернуть память')
                    : memoryText(context, 'Expand memory', 'Раскрыть память'),
                onPressed: () =>
                    context.read<MemoryBloc>().add(const MemoryListToggled()),
                icon: FamiliarIcon(
                  state.expanded
                      ? FamiliarGlyph.expandLess
                      : FamiliarGlyph.expandMore,
                ),
              ),
            ],
          ),
        ),
        if (state.expanded) ...[
          const SizedBox(height: 8),
          if (state.failed) const MemoryFailureNotice(),
          for (final record in state.items) ...[
            GlassPanel(
              padding: const EdgeInsets.all(12),
              child: FamiliarTap(
                key: Key('memoryRecord:${record.id}'),
                borderRadius: BorderRadius.circular(12),
                onTap: () => openMemoryDetail(context, record.id),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FamiliarIcon(
                      record.origin == MemoryOrigin.active
                          ? FamiliarGlyph.bookmarkOutline
                          : FamiliarGlyph.lightbulbOutline,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            record.fact,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          MemoryRecordMetadata(record: record),
                        ],
                      ),
                    ),
                    const FamiliarIcon(FamiliarGlyph.chevronRight),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (state.next != null || !state.started)
            FamiliarOutlinedButton(
              key: const Key('memoryMore'),
              onPressed: () =>
                  context.read<MemoryBloc>().add(const MemoryMoreRequested()),
              child: Text(
                memoryText(
                  context,
                  'Show more (${state.items.length}/${state.summary.records})',
                  'Показать больше (${state.items.length}/${state.summary.records})',
                ),
              ),
            )
          else if (state.items.isEmpty)
            Text(
              memoryText(
                context,
                'No local demo facts',
                'Нет локальных демо-фактов',
              ),
            ),
        ],
      ],
    ),
  );
}
