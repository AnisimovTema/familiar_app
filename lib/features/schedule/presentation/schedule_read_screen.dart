import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../domain/schedule.dart';
import '../../auth/presentation/auth_bloc.dart';
import '../domain/schedule_read.dart';
import 'schedule_labels.dart';
import 'schedule_read_bloc.dart';

/// Separate fixture-only route. It has no provider permissions, scheduling or
/// controls that change a Core record. The demo remains the default app route.
class ScheduleReadScreen extends StatefulWidget {
  const ScheduleReadScreen({super.key});
  @override
  State<ScheduleReadScreen> createState() => _ScheduleReadScreenState();
}

class _ScheduleReadScreenState extends State<ScheduleReadScreen> {
  late final ScheduleReadBloc _bloc;
  final _collapsed = <ScheduleKind>{};

  @override
  void initState() {
    super.initState();
    _bloc = context.read<ScheduleReadBloc>();
    final auth = context.read<AuthBloc?>();
    if (auth == null || _bloc.bindAppSession(auth.state.session?.id)) {
      _bloc.refresh();
    }
  }

  @override
  void dispose() {
    _bloc.clearVisible();
    super.dispose();
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<ScheduleReadBloc, ScheduleReadState>(
    builder: (context, state) => GlassFeaturePage(
      title: scheduleHeading(context),
      trailing: IconButton(
        key: const Key('scheduleReadRefresh'),
        icon: const Icon(Icons.refresh),
        tooltip: scheduleText(context, 'Refresh', 'Обновить'),
        onPressed: _bloc.refresh,
      ),
      children: [
        Text(
          scheduleText(
            context,
            'Isolated Core fixture • read only',
            'Изолированный контур Core • только чтение',
          ),
          key: const Key('scheduleReadLabel'),
          style: Theme.of(context).textTheme.labelMedium,
        ),
        const SizedBox(height: 8),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                scheduleText(
                  context,
                  'Your calendar is not connected',
                  'Твой календарь не подключён',
                ),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                scheduleText(
                  context,
                  'This is a read-only list of source records. Calendar writes, notifications and editing are unavailable.',
                  'Это список исходных записей только для чтения. Запись в календарь, уведомления и редактирование недоступны.',
                ),
                key: const Key('scheduleReadOnly'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (state.revoked)
          GlassPanel(
            child: Text(
              scheduleText(
                context,
                'Access to this scope is unavailable.',
                'Доступ к этой области недоступен.',
              ),
              key: const Key('scheduleReadRevoked'),
            ),
          )
        else
          for (final kind in ScheduleKind.values) ...[
            _group(context, kind, state.collection(kind)),
            const SizedBox(height: 8),
          ],
      ],
    ),
  );

  Widget _group(
    BuildContext context,
    ScheduleKind kind,
    ScheduleReadCollection collection,
  ) {
    final collapsed = _collapsed.contains(kind);
    final heading = kind == ScheduleKind.reminder
        ? scheduleText(context, 'Reminders', 'Напоминания')
        : scheduleText(context, 'Events', 'События');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassPanel(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$heading · ${collection.items.length}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                key: Key('scheduleReadGroup:${kind.name}'),
                tooltip: collapsed
                    ? scheduleText(context, 'Expand', 'Раскрыть')
                    : scheduleText(context, 'Collapse', 'Свернуть'),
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
          if (collection.stage == ScheduleReadStage.error)
            Text(
              scheduleText(
                context,
                'Could not load a verified list. Refresh to try again.',
                'Не удалось получить проверенный список. Обновите.',
              ),
              key: Key('scheduleReadError:${kind.name}'),
            )
          else if (collection.stage == ScheduleReadStage.loading ||
              collection.stage == ScheduleReadStage.idle)
            const Center(child: CircularProgressIndicator())
          else if (collection.items.isEmpty)
            Text(
              scheduleText(context, 'No records', 'Записей нет'),
              key: Key('scheduleReadEmpty:${kind.name}'),
            )
          else
            for (final item in collection.items) ...[
              _ScheduleReadCard(item: item),
              const SizedBox(height: 8),
            ],
          if (collection.stage == ScheduleReadStage.paging)
            const Center(child: CircularProgressIndicator()),
          if (collection.stage == ScheduleReadStage.ready &&
              collection.nextCursor != null &&
              collection.items.length < ScheduleReadBloc.maxVisible)
            TextButton(
              key: Key('scheduleReadMore:${kind.name}'),
              onPressed: () => _bloc.more(kind),
              child: Text(
                scheduleText(context, 'Show more', 'Показать больше'),
              ),
            ),
        ],
      ],
    );
  }
}

class _ScheduleReadCard extends StatelessWidget {
  const _ScheduleReadCard({required this.item});
  final ScheduleReadItem item;

  String _time(ScheduleReadTime? value, BuildContext c) => switch (value) {
    ScheduleReadDate(:final isoDate) =>
      '$isoDate (${scheduleText(c, 'date only', 'только дата')})',
    ScheduleReadInstant(:final sourceText, :final zone) =>
      zone == null
          ? sourceText
          : '$sourceText · ${scheduleText(c, 'source zone', 'зона источника')}: $zone',
    null => scheduleText(c, 'Not specified', 'Не задано'),
  };

  String _status(
    ScheduleReadStatus? status,
    BuildContext c,
  ) => switch (status) {
    ScheduleReadStatus.pending => scheduleText(c, 'Pending', 'Ожидает'),
    ScheduleReadStatus.delivered => scheduleText(
      c,
      'Recorded as delivered in chat',
      'Отмечено доставленным в чате',
    ),
    ScheduleReadStatus.cancelled => scheduleText(c, 'Cancelled', 'Отменено'),
    ScheduleReadStatus.planned => scheduleText(c, 'Planned', 'Запланировано'),
    null => scheduleText(c, 'Not specified', 'Не задан'),
  };
  String _reminderState(ScheduleReminderState? status, BuildContext c) =>
      switch (status) {
        ScheduleReminderState.none => scheduleText(
          c,
          'No reminder',
          'Без напоминания',
        ),
        ScheduleReminderState.unknown => scheduleText(
          c,
          'Original reminder mode unknown',
          'Исходный режим напоминания неизвестен',
        ),
        ScheduleReminderState.pending => scheduleText(c, 'Pending', 'Ожидает'),
        ScheduleReminderState.delivered => scheduleText(
          c,
          'Recorded as delivered in chat',
          'Отмечено доставленным в чате',
        ),
        ScheduleReminderState.cancelled => scheduleText(
          c,
          'Cancelled',
          'Отменено',
        ),
        null => scheduleText(c, 'Not available', 'Нет данных'),
      };

  @override
  Widget build(BuildContext context) => GlassPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          item.title,
          key: Key('scheduleReadRow:${item.kind.name}:${item.id}'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        if (item.kind == ScheduleKind.reminder)
          Text(
            '${scheduleText(context, 'Reminder trigger', 'Время напоминания')}: ${_time(item.trigger, context)}',
          )
        else
          Text(
            '${scheduleText(context, 'Starts', 'Начало')}: ${_time(item.start, context)}',
          ),
        if (item.kind == ScheduleKind.event)
          Text(
            '${scheduleText(context, 'Event reminder', 'Напоминание о событии')}: ${_reminderState(item.reminderState, context)}',
          ),
        if (item.kind == ScheduleKind.event && item.trigger != null)
          Text(
            '${scheduleText(context, 'Reminder trigger', 'Время напоминания')}: ${_time(item.trigger, context)}',
          ),
        if (item.kind == ScheduleKind.event)
          Text(
            '${scheduleText(context, 'Ends', 'Конец')}: ${_time(item.end, context)}',
          ),
        Text(
          '${scheduleText(context, 'Deadline', 'Срок')}: ${_time(item.deadline, context)}',
        ),
        Text(
          '${scheduleText(context, 'Status', 'Статус')}: ${_status(item.status, context)}',
        ),
        Text(
          '${scheduleText(context, 'Repeat', 'Повтор')}: ${item.recurrence ?? scheduleText(context, 'Not available', 'Нет данных')}',
        ),
        if (item.origin != null)
          Text(
            scheduleText(
              context,
              item.origin == ScheduleReadOrigin.ownerTurn
                  ? 'Verified owner turn'
                  : 'Verified owner proposal',
              item.origin == ScheduleReadOrigin.ownerTurn
                  ? 'Подтверждённое сообщение владельца'
                  : 'Подтверждённое предложение владельца',
            ),
          ),
        if (item.notes != null && item.notes!.isNotEmpty) Text(item.notes!),
      ],
    ),
  );
}
