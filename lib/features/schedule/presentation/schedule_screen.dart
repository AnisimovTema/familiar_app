import 'package:familiar/shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_fields.dart';
import '../../../shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../../auth/presentation/auth_bloc.dart';
import '../domain/schedule.dart';
import 'schedule_bloc.dart';
import 'schedule_labels.dart';
import 'schedule_read_bloc.dart';
import 'schedule_read_screen.dart';

void openSchedule(BuildContext context) {
  // Default app has no scoped fixture provider. Never mix read-only and demo.
  final read = context.read<ScheduleReadBloc?>();
  if (read == null) {
    _open(context, const ScheduleScreen());
    return;
  }
  final auth = context.read<AuthBloc?>();
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: read,
        child: auth == null
            ? const ScheduleReadScreen()
            : BlocProvider.value(
                value: auth,
                child: BlocBuilder<AuthBloc, AuthState>(
                  builder: (_, state) => state.stage == AuthStage.unlocked
                      ? const ScheduleReadScreen()
                      : const SizedBox.shrink(),
                ),
              ),
      ),
    ),
  );
}

void _open(BuildContext context, Widget screen) {
  final bloc = context.read<ScheduleBloc>();
  final auth = context.read<AuthBloc?>();
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: auth == null
            ? screen
            : BlocProvider.value(
                value: auth,
                child: BlocBuilder<AuthBloc, AuthState>(
                  builder: (_, state) => state.stage == AuthStage.unlocked
                      ? screen
                      : const SizedBox.shrink(),
                ),
              ),
      ),
    ),
  );
}

class ScheduleScreen extends StatelessWidget {
  const ScheduleScreen({super.key});
  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<ScheduleBloc, ScheduleState>(
    builder: (context, state) => GlassFeaturePage(
      title: scheduleHeading(context),
      trailing: FamiliarIconButton(
        key: const Key('scheduleCreate'),
        icon: const FamiliarIcon(FamiliarGlyph.add),
        tooltip: scheduleText(
          context,
          'Create local item',
          'Создать локальную запись',
        ),
        onPressed: () => _open(context, const ScheduleEditor()),
      ),
      children: [
        Text(
          scheduleDemo(context),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      scheduleText(
                        context,
                        'System calendar',
                        'Системный календарь',
                      ),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  FamiliarIconButton(
                    key: const Key('scheduleCalendarDisabled'),
                    tooltip: scheduleText(
                      context,
                      'Calendar integration not connected',
                      'Календарь пока не подключён',
                    ),
                    onPressed: null,
                    icon: const FamiliarIcon(
                      FamiliarGlyph.calendarMonthOutlined,
                    ),
                  ),
                ],
              ),
              Text(
                scheduleText(
                  context,
                  'Open in your calendar will be available after integration.',
                  'Открытие в твоём календаре появится после подключения.',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (state.failed) const _ScheduleFailure(),
        _ScheduleFilters(state: state),
        const SizedBox(height: 8),
        for (final group in ScheduleGroup.values) ...[
          _ScheduleGroup(group: group, state: state),
          const SizedBox(height: 8),
        ],
      ],
    ),
  );
}

class _ScheduleFilters extends StatelessWidget {
  const _ScheduleFilters({required this.state});
  final ScheduleState state;
  @override
  Widget build(BuildContext context) => GlassPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                scheduleText(context, 'Filters', 'Фильтры'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            FamiliarIconButton(
              key: const Key('scheduleRefresh'),
              tooltip: scheduleText(
                context,
                'Refresh local dates',
                'Обновить локальные даты',
              ),
              onPressed: () =>
                  context.read<ScheduleBloc>().add(const ScheduleRefreshed()),
              icon: const FamiliarIcon(FamiliarGlyph.refresh),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final kind in <ScheduleKind?>[null, ...ScheduleKind.values])
              FamiliarFilterChip(
                key: Key('scheduleKindFilter:${kind?.name ?? 'all'}'),
                label: Text(
                  kind == null
                      ? scheduleText(context, 'All types', 'Все типы')
                      : scheduleKind(context, kind),
                ),
                selected: state.kind == kind,
                onSelected: (_) =>
                    context.read<ScheduleBloc>().add(ScheduleKindChanged(kind)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final status in <ScheduleStatus?>[
              null,
              ...ScheduleStatus.values,
            ])
              FamiliarFilterChip(
                key: Key('scheduleStatusFilter:${status?.name ?? 'all'}'),
                label: Text(
                  status == null
                      ? scheduleText(context, 'All statuses', 'Все статусы')
                      : scheduleStatus(context, status),
                ),
                selected: state.status == status,
                onSelected: (_) => context.read<ScheduleBloc>().add(
                  ScheduleStatusFilterChanged(status),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        FamiliarSelectField<ScheduleDateFilter>(
          key: const Key('scheduleDateFilter'),
          initialValue: state.date,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: scheduleText(context, 'Date filter', 'Фильтр по дате'),
          ),
          items: [
            for (final filter in ScheduleDateFilter.values)
              FamiliarOption(
                value: filter,
                child: Text(scheduleDateFilter(context, filter)),
              ),
          ],
          onChanged: (value) {
            if (value != null) {
              context.read<ScheduleBloc>().add(
                ScheduleDateFilterChanged(value),
              );
            }
          },
        ),
      ],
    ),
  );
}

class _ScheduleGroup extends StatelessWidget {
  const _ScheduleGroup({required this.group, required this.state});
  final ScheduleGroup group;
  final ScheduleState state;
  @override
  Widget build(BuildContext context) {
    final items = state.group(group);
    final expanded = !state.collapsed.contains(group);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassPanel(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${scheduleGroupName(context, group)} · ${items.length}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              FamiliarIconButton(
                key: Key('scheduleGroup:${group.name}'),
                tooltip: expanded
                    ? scheduleText(context, 'Collapse', 'Свернуть')
                    : scheduleText(context, 'Expand', 'Раскрыть'),
                onPressed: () => context.read<ScheduleBloc>().add(
                  ScheduleGroupToggled(group),
                ),
                icon: FamiliarIcon(
                  expanded
                      ? FamiliarGlyph.expandLess
                      : FamiliarGlyph.expandMore,
                ),
              ),
            ],
          ),
        ),
        if (expanded) ...[
          const SizedBox(height: 8),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                scheduleText(
                  context,
                  'Nothing here for these filters.',
                  'Нет записей по этим фильтрам.',
                ),
              ),
            ),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in items)
                    SizedBox(
                      width: width >= 560 && item.title.length <= 52
                          ? (width - 8) / 2
                          : width,
                      child: ScheduleTile(
                        key: Key('scheduleItem:${item.id}'),
                        item: item,
                        state: state,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class _ScheduleFailure extends StatelessWidget {
  const _ScheduleFailure();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      scheduleText(
        context,
        'Local demo change could not be saved. Check dates and limits.',
        'Локальное изменение не сохранено. Проверь даты и ограничения.',
      ),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

class ScheduleTile extends StatelessWidget {
  const ScheduleTile({required this.item, required this.state, super.key});
  final ScheduleItem item;
  final ScheduleState state;
  @override
  Widget build(BuildContext context) => GlassPanel(
    padding: const EdgeInsets.all(12),
    child: FamiliarTap(
      key: Key('scheduleDetail:${item.id}'),
      borderRadius: BorderRadius.circular(12),
      onTap: () => _open(context, ScheduleDetail(id: item.id)),
      child: Row(
        children: [
          FamiliarIcon(
            item.kind == ScheduleKind.reminder
                ? FamiliarGlyph.notificationsNone
                : FamiliarGlyph.eventOutlined,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                _ScheduleMetadata(item: item, state: state),
              ],
            ),
          ),
          const FamiliarIcon(FamiliarGlyph.chevronRight),
        ],
      ),
    ),
  );
}

class _ScheduleMetadata extends StatelessWidget {
  const _ScheduleMetadata({required this.item, required this.state});
  final ScheduleItem item;
  final ScheduleState state;
  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    final associated = item.linkedReminderId != null
        ? state.find(item.linkedReminderId!)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${scheduleKind(context, item.kind)} · ${scheduleStatus(context, item.status)}',
          style: style,
        ),
        Text(
          '${item.kind == ScheduleKind.reminder ? scheduleText(context, 'Remind at', 'Напомнить') : scheduleText(context, 'Starts', 'Начало')}: ${scheduleDate(context, item.startsAt)}',
          style: style,
        ),
        if (item.endsAt != null)
          Text(
            '${scheduleText(context, 'Ends', 'Конец')}: ${scheduleDate(context, item.endsAt!)}',
            style: style,
          ),
        if (item.recurrence != ScheduleRecurrence.none)
          Text(
            '${scheduleRecurrence(context, item.recurrence)} · ${scheduleText(context, 'rule only', 'только правило')}',
            style: style,
          ),
        if (associated != null)
          Text(
            '${scheduleText(context, 'Linked reminder', 'Связанное напоминание')}: ${scheduleStatus(context, associated.status)}',
            style: style,
          ),
        if (item.linkedEventId != null)
          Text(
            scheduleText(
              context,
              'Linked event reminder',
              'Напоминание к событию',
            ),
            style: style,
          ),
      ],
    );
  }
}

class ScheduleDetail extends StatelessWidget {
  const ScheduleDetail({required this.id, super.key});
  final String id;
  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<ScheduleBloc, ScheduleState>(
    builder: (context, state) {
      final item = state.find(id);
      if (item == null) {
        return GlassFeaturePage(
          title: scheduleHeading(context),
          children: [
            Text(scheduleText(context, 'Item not found', 'Запись не найдена')),
          ],
        );
      }
      final linkId = item.linkedReminderId ?? item.linkedEventId;
      final linked = linkId == null ? null : state.find(linkId);
      final base = item.startsAt.isAfter(state.now) ? item.startsAt : state.now;
      final postponed = base.add(const Duration(hours: 1));
      final canPostpone =
          item.kind == ScheduleKind.reminder &&
          item.status == ScheduleStatus.active &&
          (linked == null || !postponed.isAfter(linked.startsAt));
      return GlassFeaturePage(
        title: scheduleKind(context, item.kind),
        trailing: FamiliarIconButton(
          key: const Key('scheduleEdit'),
          tooltip: scheduleText(
            context,
            'Edit local item',
            'Изменить локальную запись',
          ),
          icon: const FamiliarIcon(FamiliarGlyph.editOutlined),
          onPressed: () =>
              _open(context, ScheduleEditor(item: item, linked: linked)),
        ),
        children: [
          Text(
            scheduleDemo(context),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          if (state.failed) const _ScheduleFailure(),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  item.title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                _ScheduleMetadata(item: item, state: state),
                const SizedBox(height: 8),
                if (linked != null)
                  FamiliarTile(
                    key: const Key('scheduleLinked'),
                    contentPadding: EdgeInsets.zero,
                    leading: const FamiliarIcon(FamiliarGlyph.link),
                    title: Text(linked.title),
                    subtitle: Text(
                      '${scheduleKind(context, linked.kind)} · ${scheduleDate(context, linked.startsAt)}',
                    ),
                    trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                    onTap: () => _open(context, ScheduleDetail(id: linked.id)),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (item.status == ScheduleStatus.active) ...[
                      FamiliarOutlinedButton(
                        key: const Key('scheduleComplete'),
                        onPressed: () => context.read<ScheduleBloc>().add(
                          ScheduleStatusChanged(id, ScheduleStatus.completed),
                        ),
                        child: Text(
                          scheduleText(
                            context,
                            'Complete locally',
                            'Завершить локально',
                          ),
                        ),
                      ),
                      FamiliarOutlinedButton(
                        key: const Key('scheduleDismiss'),
                        onPressed: () => context.read<ScheduleBloc>().add(
                          ScheduleStatusChanged(id, ScheduleStatus.dismissed),
                        ),
                        child: Text(
                          scheduleText(
                            context,
                            'Dismiss locally',
                            'Отклонить локально',
                          ),
                        ),
                      ),
                      if (item.kind == ScheduleKind.reminder)
                        FamiliarOutlinedButton(
                          key: const Key('schedulePostpone'),
                          onPressed: canPostpone
                              ? () => context.read<ScheduleBloc>().add(
                                  SchedulePostponeHour(id),
                                )
                              : null,
                          child: Text(
                            scheduleText(
                              context,
                              'Postpone 1h locally',
                              'Отложить на час локально',
                            ),
                          ),
                        ),
                    ] else
                      FamiliarOutlinedButton(
                        key: const Key('scheduleReopen'),
                        onPressed: () => context.read<ScheduleBloc>().add(
                          ScheduleStatusChanged(id, ScheduleStatus.active),
                        ),
                        child: Text(
                          scheduleText(
                            context,
                            'Reopen locally',
                            'Возобновить локально',
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  scheduleText(context, 'Notes', 'Заметки'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  item.notes.isEmpty
                      ? scheduleText(context, 'No notes', 'Нет заметок')
                      : item.notes,
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

class ScheduleEditor extends StatefulWidget {
  const ScheduleEditor({this.item, this.linked, super.key});
  final ScheduleItem? item;
  final ScheduleItem? linked;
  @override
  State<ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends State<ScheduleEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title, _notes;
  late ScheduleKind _kind;
  late ScheduleRecurrence _recurrence;
  late DateTime _start;
  DateTime? _end, _eventReminder;
  bool _invalidDates = false;
  bool get _linkedReminder => widget.item?.linkedEventId != null;
  @override
  void initState() {
    super.initState();
    final item = widget.item;
    final now = DateTime.now();
    _kind = item?.kind ?? ScheduleKind.reminder;
    _recurrence = item?.recurrence ?? ScheduleRecurrence.none;
    _start =
        item?.startsAt ??
        DateTime(now.year, now.month, now.day, now.hour + 1, now.minute);
    _end = item?.endsAt;
    _eventReminder = item?.kind == ScheduleKind.event
        ? widget.linked?.startsAt
        : null;
    _title = TextEditingController(text: item?.title ?? '');
    _notes = TextEditingController(text: item?.notes ?? '');
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  ScheduleDraft _draft() => ScheduleDraft(
    kind: _kind,
    title: _title.text,
    startsAt: _start,
    endsAt: _kind == ScheduleKind.event ? _end : null,
    eventReminderAt: _kind == ScheduleKind.event ? _eventReminder : null,
    recurrence: _recurrence,
    notes: _notes.text,
  );
  void _save() {
    final draft = _draft();
    final valid = _form.currentState!.validate();
    final datesValid =
        (_end == null || !_end!.isBefore(_start)) &&
        (_eventReminder == null || !_eventReminder!.isAfter(_start)) &&
        (!_linkedReminder ||
            widget.linked == null ||
            !_start.isAfter(widget.linked!.startsAt));
    if (!datesValid) {
      setState(() => _invalidDates = true);
      return;
    }
    if (!valid || !draft.valid) return;
    final bloc = context.read<ScheduleBloc>();
    final item = widget.item;
    bloc.add(
      item == null ? ScheduleCreated(draft) : ScheduleEdited(item.id, draft),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => GlassFeaturePage(
    title: widget.item == null
        ? scheduleText(context, 'Create local item', 'Создать локальную запись')
        : scheduleText(context, 'Edit local item', 'Изменить локальную запись'),
    children: [
      Text(scheduleDemo(context)),
      const SizedBox(height: 8),
      Form(
        key: _form,
        child: GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FamiliarSelectField<ScheduleKind>(
                key: const Key('scheduleKind'),
                initialValue: _kind,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: scheduleText(context, 'Type', 'Тип'),
                ),
                items: [
                  for (final kind in ScheduleKind.values)
                    FamiliarOption(
                      value: kind,
                      child: Text(scheduleKind(context, kind)),
                    ),
                ],
                onChanged: widget.item != null
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() {
                            _kind = value;
                            _end = null;
                            _eventReminder = null;
                            _invalidDates = false;
                          });
                        }
                      },
              ),
              const SizedBox(height: 8),
              Text(
                _kind == ScheduleKind.reminder
                    ? scheduleText(
                        context,
                        'When to notify (demo only).',
                        'Когда напомнить (только демо).',
                      )
                    : scheduleText(
                        context,
                        'Date or period, optionally linked to a reminder.',
                        'Дата или период, при желании связанное напоминание.',
                      ),
              ),
              const SizedBox(height: 8),
              FamiliarFormField(
                key: const Key('scheduleTitle'),
                controller: _title,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: scheduleText(context, 'Title', 'Название'),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? scheduleText(context, 'Enter a title', 'Введи название')
                    : null,
              ),
              const SizedBox(height: 8),
              _DateTimeField(
                key: const Key('scheduleStart'),
                label: _kind == ScheduleKind.reminder
                    ? scheduleText(context, 'Remind at', 'Напомнить')
                    : scheduleText(context, 'Starts', 'Начало'),
                value: _start,
                initial: _start,
                onChanged: (value) {
                  if (value != null) setState(() => _start = value);
                },
              ),
              if (_kind == ScheduleKind.event) ...[
                const SizedBox(height: 8),
                _DateTimeField(
                  key: const Key('scheduleEnd'),
                  label: scheduleText(
                    context,
                    'Optional end',
                    'Конец (необязательно)',
                  ),
                  value: _end,
                  initial: _start.add(const Duration(hours: 1)),
                  clearable: true,
                  onChanged: (value) => setState(() => _end = value),
                ),
                const SizedBox(height: 8),
                _DateTimeField(
                  key: const Key('scheduleEventReminder'),
                  label: scheduleText(
                    context,
                    'Optional linked reminder',
                    'Связанное напоминание (необязательно)',
                  ),
                  value: _eventReminder,
                  initial: _start.subtract(const Duration(minutes: 15)),
                  clearable: true,
                  onChanged: (value) => setState(() => _eventReminder = value),
                ),
              ],
              if (_invalidDates)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    scheduleText(
                      context,
                      'End must be at/after start; linked reminder must be at/before event start.',
                      'Конец не раньше начала; напоминание не позже начала события.',
                    ),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              FamiliarSelectField<ScheduleRecurrence>(
                key: const Key('scheduleRecurrence'),
                initialValue: _recurrence,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: scheduleText(
                    context,
                    'Repeat rule (demo)',
                    'Правило повтора (демо)',
                  ),
                ),
                items: [
                  for (final recurrence in ScheduleRecurrence.values)
                    FamiliarOption(
                      value: recurrence,
                      child: Text(scheduleRecurrence(context, recurrence)),
                    ),
                ],
                onChanged: _linkedReminder
                    ? null
                    : (value) {
                        if (value != null) setState(() => _recurrence = value);
                      },
              ),
              const SizedBox(height: 8),
              FamiliarFormField(
                key: const Key('scheduleNotes'),
                controller: _notes,
                maxLength: 2000,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: scheduleText(context, 'Notes', 'Заметки'),
                ),
              ),
              const SizedBox(height: 12),
              FamiliarFilledButton(
                key: const Key('scheduleSave'),
                onPressed: _save,
                child: Text(
                  scheduleText(context, 'Save locally', 'Сохранить локально'),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class _DateTimeField extends StatelessWidget {
  const _DateTimeField({
    required this.label,
    required this.value,
    required this.initial,
    required this.onChanged,
    this.clearable = false,
    super.key,
  });
  final String label;
  final DateTime? value;
  final DateTime initial;
  final ValueChanged<DateTime?> onChanged;
  final bool clearable;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: value ?? initial,
      firstDate: DateTime(now.year - 10),
      lastDate: DateTime(now.year + 20, 12, 31),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(value ?? initial),
    );
    if (time == null || !context.mounted) return;
    onChanged(
      DateTime(date.year, date.month, date.day, time.hour, time.minute),
    );
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: FamiliarOutlinedButton(
          onPressed: () => _pick(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(label),
                if (value != null) Text(scheduleDate(context, value!)),
              ],
            ),
          ),
        ),
      ),
      if (clearable && value != null)
        FamiliarIconButton(
          tooltip: scheduleText(context, 'Clear date', 'Убрать дату'),
          onPressed: () => onChanged(null),
          icon: const FamiliarIcon(FamiliarGlyph.close),
        ),
    ],
  );
}
