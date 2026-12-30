import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../domain/organizer_read.dart';
import 'organizer_labels.dart';
import 'organizer_read_bloc.dart';

/// Separate read-only UI adapter: no local demo write controls, no optimistic
/// mutation, no action inference. Only explicitly verified fields are rendered.
class OrganizerReadScreen extends StatefulWidget {
  const OrganizerReadScreen({super.key});
  @override
  State<OrganizerReadScreen> createState() => _OrganizerReadScreenState();
}

String _status(BuildContext c, OrganizerReadStatus status) => switch (status) {
  OrganizerReadStatus.todo => orgText(c, 'To do', 'Запланировано'),
  OrganizerReadStatus.doing => orgText(c, 'In progress', 'В работе'),
  OrganizerReadStatus.blocked => orgText(c, 'Blocked', 'Заблокировано'),
  OrganizerReadStatus.active => orgText(c, 'Active', 'Активна'),
  OrganizerReadStatus.paused => orgText(c, 'Paused', 'На паузе'),
  OrganizerReadStatus.done => orgText(c, 'Done', 'Завершено'),
  OrganizerReadStatus.cancelled => orgText(c, 'Cancelled', 'Отменено'),
};

class _OrganizerReadScreenState extends State<OrganizerReadScreen> {
  final _expanded = <OrganizerReadKey>{};
  final _collapsed = <OrganizerReadKind>{};
  @override
  void initState() {
    super.initState();
    context.read<OrganizerReadBloc>().refresh();
  }

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<OrganizerReadBloc>();
    return BlocBuilder<OrganizerReadBloc, OrganizerReadState>(
      builder: (context, state) {
        final ru = Localizations.localeOf(context).languageCode == 'ru';
        return GlassFeaturePage(
          title: orgHeading(context),
          trailing: IconButton(
            key: const Key('organizerReadRefresh'),
            tooltip: ru ? 'Обновить' : 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(_expanded.clear);
              bloc.refresh();
            },
          ),
          children: [
            Text(
              ru
                  ? 'Изолированный контур Core • только чтение'
                  : 'Isolated Core fixture • read only',
              key: const Key('organizerReadLabel'),
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 8),
            GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.lock_outline),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          ru
                              ? 'Создание, изменение, выполнение, удаление и архивирование отключены.'
                              : 'Create, edit, complete, delete and archive are disabled.',
                          key: const Key('organizerReadOnly'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    ru
                        ? 'Личная доска Core. Исполнитель задач не задан; поручения Ассистессы пока не поддерживаются.'
                        : 'Core personal board. Task assignee is unspecified; Assistessa assignments are not supported.',
                    key: const Key('organizerReadAssigneeUnsupported'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (state.revoked)
              GlassPanel(
                child: Text(
                  ru
                      ? 'Доступ к этой области недоступен.'
                      : 'Access to this scope is unavailable.',
                  key: const Key('organizerReadError'),
                ),
              )
            else
              for (final kind in OrganizerReadKind.values) ...[
                _group(context, kind, state, bloc),
                const SizedBox(height: 8),
              ],
          ],
        );
      },
    );
  }

  String _heading(BuildContext c, OrganizerReadKind kind) => switch (kind) {
    OrganizerReadKind.goal => orgText(c, 'Goals', 'Цели'),
    OrganizerReadKind.task => orgText(
      c,
      'Tasks on personal board',
      'Задачи личной доски',
    ),
  };

  Widget _group(
    BuildContext context,
    OrganizerReadKind kind,
    OrganizerReadState state,
    OrganizerReadBloc bloc,
  ) {
    final collapsed = _collapsed.contains(kind),
        ru = Localizations.localeOf(context).languageCode == 'ru';
    final collection = state.collection(kind);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassPanel(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${_heading(context, kind)} · ${collection.items.length} ${ru ? 'загружено' : 'loaded'}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                key: Key('organizerReadGroup:${kind.name}'),
                tooltip: collapsed
                    ? (ru ? 'Раскрыть' : 'Expand')
                    : (ru ? 'Свернуть' : 'Collapse'),
                icon: Icon(collapsed ? Icons.expand_more : Icons.expand_less),
                onPressed: () => setState(() {
                  if (!_collapsed.remove(kind)) _collapsed.add(kind);
                }),
              ),
            ],
          ),
        ),
        if (!collapsed) ...[
          const SizedBox(height: 8),
          if (collection.stage == OrganizerReadStage.error)
            Text(
              ru
                  ? 'Не удалось получить проверенный список. Обновите.'
                  : 'Could not load a verified list. Refresh to try again.',
              key: Key('organizerReadError:${kind.name}'),
            )
          else if (collection.stage == OrganizerReadStage.loading ||
              collection.stage == OrganizerReadStage.idle)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: CircularProgressIndicator(
                  key: Key('organizerReadLoading:${kind.name}'),
                ),
              ),
            )
          else ...[
            if (collection.items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(ru ? 'Нет записей.' : 'No entries.'),
              ),
            LayoutBuilder(
              builder: (context, constraints) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in collection.items)
                    SizedBox(
                      width:
                          constraints.maxWidth >= 560 &&
                              item.progress.total == 0
                          ? (constraints.maxWidth - 8) / 2
                          : constraints.maxWidth,
                      child: _ReadTile(
                        item: item,
                        expanded: _expanded.contains(item.key),
                        detail: state.details[item.key],
                        onMore: () => bloc.moreChildren(item.key),
                        onToggle: () {
                          final opened = !_expanded.contains(item.key);
                          setState(() {
                            if (opened) {
                              _expanded.add(item.key);
                            } else {
                              _expanded.remove(item.key);
                            }
                          });
                          if (opened) bloc.loadDetail(item.key);
                        },
                      ),
                    ),
                ],
              ),
            ),
            if (collection.stage == OrganizerReadStage.paging)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (collection.hasMore &&
                collection.items.length < OrganizerReadBloc.maxVisible)
              TextButton(
                key: Key('organizerReadMore:${kind.name}'),
                onPressed: () => bloc.more(kind),
                child: Text(ru ? 'Показать больше' : 'Show more'),
              ),
          ],
        ],
      ],
    );
  }
}

class _ReadTile extends StatelessWidget {
  const _ReadTile({
    required this.item,
    required this.expanded,
    required this.detail,
    required this.onToggle,
    required this.onMore,
  });
  final OrganizerReadItem item;
  final bool expanded;
  final OrganizerReadDetail? detail;
  final VoidCallback onToggle, onMore;
  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru',
        theme = Theme.of(context);
    final progress = item.progress;
    return GlassPanel(
      key: Key('organizerReadItem:${item.ref}'),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${item.ref} · v${item.revision}',
            style: theme.textTheme.labelSmall,
          ),
          Text(item.title, style: theme.textTheme.titleMedium),
          Text(
            '${ru ? 'Статус' : 'Status'}: ${_status(context, item.status)}',
            key: Key('organizerReadStatus:${item.ref}'),
          ),
          if (item.dueDate != null)
            Text('${ru ? 'Срок' : 'Due'}: ${orgDate(context, item.dueDate!)}'),
          if (item.goalId != null)
            Text('${ru ? 'Цель' : 'Goal'}: G${item.goalId}'),
          if (progress.total > 0) ...[
            const SizedBox(height: 8),
            Text(
              '${progress.done}/${progress.included} ${item.kind == OrganizerReadKind.goal ? (ru ? 'задач' : 'tasks') : (ru ? 'подзадач' : 'subtasks')}',
              key: Key('organizerReadProgress:${item.ref}'),
            ),
            if (progress.included > 0)
              LinearProgressIndicator(
                value: progress.ratio,
                borderRadius: BorderRadius.circular(8),
              ),
            if (progress.cancelled > 0)
              Text(
                ru
                    ? 'Отменено: ${progress.cancelled}'
                    : 'Cancelled: ${progress.cancelled}',
              ),
            if (progress.included == 0)
              Text(ru ? 'Нет учитываемых этапов.' : 'No eligible children.'),
          ],
          TextButton(
            key: Key('organizerReadDetails:${item.ref}'),
            onPressed: onToggle,
            child: Text(
              expanded
                  ? (ru ? 'Свернуть детали' : 'Hide details')
                  : (ru ? 'Показать детали' : 'Show details'),
            ),
          ),
          if (expanded) ...[
            if (detail == null || detail!.stage == OrganizerReadStage.loading)
              const Center(child: CircularProgressIndicator())
            else if (detail!.stage == OrganizerReadStage.error)
              Text(
                ru
                    ? 'Детали недоступны или изменились. Обновите список.'
                    : 'Details unavailable or changed. Refresh the list.',
                key: Key('organizerReadDetailError:${item.ref}'),
              )
            else ...[
              if (detail!.item?.criterion?.isNotEmpty == true)
                Text(
                  '${ru ? 'Критерий' : 'Criterion'}: ${detail!.item!.criterion}',
                ),
              if (detail!.item?.nextStep?.isNotEmpty == true)
                Text(
                  '${ru ? 'Следующий шаг' : 'Next step'}: ${detail!.item!.nextStep}',
                ),
              if (detail!.item?.note?.isNotEmpty == true)
                Text(detail!.item!.note!),
              for (final child in detail!.children)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Icon(
                        child.status == OrganizerReadStatus.done
                            ? Icons.check_circle_outline
                            : child.status == OrganizerReadStatus.cancelled
                            ? Icons.cancel_outlined
                            : Icons.radio_button_unchecked,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${child.ref} · ${child.title} · ${_status(context, child.status)}',
                        ),
                      ),
                    ],
                  ),
                ),
              if (detail!.stage == OrganizerReadStage.paging)
                const Center(child: CircularProgressIndicator())
              else if (detail!.hasMore &&
                  detail!.children.length < OrganizerReadBloc.maxVisible)
                TextButton(
                  key: Key('organizerReadMoreChildren:${item.ref}'),
                  onPressed: onMore,
                  child: Text(ru ? 'Показать больше' : 'Show more'),
                ),
            ],
          ],
        ],
      ),
    );
  }
}
