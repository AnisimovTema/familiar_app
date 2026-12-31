import 'package:familiar/shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_progress.dart';
import '../../../shared/presentation/familiar_fields.dart';
import '../../../shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../../auth/presentation/auth_bloc.dart';
import '../domain/organizer.dart';
import 'organizer_bloc.dart';
import 'organizer_labels.dart';
import 'organizer_read_bloc.dart';
import 'organizer_read_screen.dart';

/// Route helper captures the current session bloc; AuthGate removes all
/// app-owned routes on background or explicit lock.
void openOrganizer(BuildContext context) {
  // Default app has no read fixture provider. A separately authorized
  // fixture/test caller may provide this scoped bloc; never mix demo data.
  final read = context.read<OrganizerReadBloc?>();
  if (read == null) {
    _open(context, const OrganizerScreen());
    return;
  }
  final auth = context.read<AuthBloc?>();
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: read,
        child: auth == null
            ? const OrganizerReadScreen()
            : BlocProvider.value(
                value: auth,
                child: BlocBuilder<AuthBloc, AuthState>(
                  builder: (_, state) => state.stage == AuthStage.unlocked
                      ? const OrganizerReadScreen()
                      : const SizedBox.shrink(),
                ),
              ),
      ),
    ),
  );
}

void _open(BuildContext context, Widget screen) {
  final bloc = context.read<OrganizerBloc>();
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

class OrganizerScreen extends StatelessWidget {
  const OrganizerScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      BlocBuilder<OrganizerBloc, OrganizerState>(
        builder: (context, state) => _OrganizerPage(
          title: orgHeading(context),
          trailing: FamiliarIconButton(
            key: const Key('organizerCreate'),
            tooltip: orgText(
              context,
              'Create local item',
              'Создать локальную запись',
            ),
            icon: const FamiliarIcon(FamiliarGlyph.add),
            onPressed: () => _open(context, const OrganizerEditor()),
          ),
          children: [
            Text(
              orgDemo(context),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            if (state.failed) _FailureNotice(),
            GlassPanel(
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final status in <OrganizerStatus?>[
                    null,
                    ...OrganizerStatus.values,
                  ])
                    FamiliarFilterChip(
                      key: Key('organizerFilter:${status?.name ?? 'all'}'),
                      label: Text(
                        status == null
                            ? orgText(context, 'All', 'Все')
                            : orgStatus(context, status),
                      ),
                      selected: state.filter == status,
                      onSelected: (_) => context.read<OrganizerBloc>().add(
                        OrganizerFilterChanged(status),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            for (final kind in OrganizerKind.values) ...[
              _OrganizerGroup(kind: kind, state: state),
              const SizedBox(height: 8),
            ],
          ],
        ),
      );
}

class _OrganizerPage extends StatelessWidget {
  const _OrganizerPage({
    required this.title,
    required this.children,
    this.trailing,
  });
  final String title;
  final Widget? trailing;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? const [
                    Color(0xFF22202A),
                    Color(0xFF312635),
                    Color(0xFF232832),
                  ]
                : const [
                    Color(0xFFFFF8EE),
                    Color(0xFFFFEEF2),
                    Color(0xFFE9E9F7),
                  ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                child: Row(
                  children: [
                    FamiliarIconButton(
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).backButtonTooltip,
                      icon: const FamiliarIcon(FamiliarGlyph.arrowBackIosNew),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    Expanded(
                      child: Text(title, style: theme.textTheme.titleLarge),
                    ),
                    ?trailing,
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1000),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: children,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FailureNotice extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      orgText(
        context,
        'Local demo change could not be saved.',
        'Локальное изменение не сохранено.',
      ),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

class _OrganizerGroup extends StatelessWidget {
  const _OrganizerGroup({required this.kind, required this.state});
  final OrganizerKind kind;
  final OrganizerState state;
  @override
  Widget build(BuildContext context) {
    final items = state.forKind(kind);
    final expanded = !state.collapsed.contains(kind);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassPanel(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${orgGroup(context, kind)} · ${items.length}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      orgDescription(context, kind),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              FamiliarIconButton(
                key: Key('organizerGroup:${kind.name}'),
                tooltip: expanded
                    ? orgText(context, 'Collapse', 'Свернуть')
                    : orgText(context, 'Expand', 'Раскрыть'),
                icon: FamiliarIcon(
                  expanded
                      ? FamiliarGlyph.expandLess
                      : FamiliarGlyph.expandMore,
                ),
                onPressed: () => context.read<OrganizerBloc>().add(
                  OrganizerGroupToggled(kind),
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
                orgText(
                  context,
                  'Nothing here for this filter.',
                  'Нет записей с таким фильтром.',
                ),
              ),
            ),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 560;
              final half = (constraints.maxWidth - 8) / 2;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in items)
                    SizedBox(
                      width:
                          wide && item.title.length <= 52 && item.steps.isEmpty
                          ? half
                          : constraints.maxWidth,
                      child: OrganizerTile(
                        key: Key('organizerItem:${item.id}'),
                        item: item,
                        expanded: state.expandedSteps.contains(item.id),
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

class OrganizerTile extends StatelessWidget {
  const OrganizerTile({required this.item, required this.expanded, super.key});
  final OrganizerItem item;
  final bool expanded;
  @override
  Widget build(BuildContext context) => GlassPanel(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FamiliarTap(
          borderRadius: BorderRadius.circular(12),
          key: Key('organizerDetail:${item.id}'),
          onTap: () => _open(context, OrganizerDetail(id: item.id)),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    _ItemMetadata(item: item),
                  ],
                ),
              ),
              const FamiliarIcon(FamiliarGlyph.chevronRight),
            ],
          ),
        ),
        if (item.steps.isNotEmpty) ...[
          const SizedBox(height: 8),
          _Progress(item: item),
          Align(
            alignment: Alignment.centerLeft,
            child: FamiliarTextButton.icon(
              key: Key('organizerSteps:${item.id}'),
              onPressed: () => context.read<OrganizerBloc>().add(
                OrganizerStepsToggled(item.id),
              ),
              icon: FamiliarIcon(
                expanded ? FamiliarGlyph.expandLess : FamiliarGlyph.expandMore,
              ),
              label: Text(
                expanded
                    ? orgText(context, 'Hide steps', 'Скрыть этапы')
                    : orgText(context, 'Show steps', 'Показать этапы'),
              ),
            ),
          ),
          if (expanded) _Steps(item: item),
        ] else
          Align(
            alignment: Alignment.centerLeft,
            child: FamiliarTextButton.icon(
              key: Key('organizerCheck:${item.id}'),
              onPressed: () => context.read<OrganizerBloc>().add(
                OrganizerStatusChanged(
                  item.id,
                  item.status == OrganizerStatus.done
                      ? OrganizerStatus.planned
                      : OrganizerStatus.done,
                ),
              ),
              icon: FamiliarIcon(
                item.status == OrganizerStatus.done
                    ? FamiliarGlyph.undo
                    : FamiliarGlyph.checkCircleOutline,
              ),
              label: Text(
                item.status == OrganizerStatus.done
                    ? orgText(context, 'Reopen demo', 'Возобновить демо')
                    : orgText(
                        context,
                        'Mark done locally',
                        'Отметить выполненным',
                      ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _ItemMetadata extends StatelessWidget {
  const _ItemMetadata({required this.item});
  final OrganizerItem item;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 3,
    children: [
      Text(
        orgStatus(context, item.status),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      Text(
        orgPriority(context, item.priority),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      if (item.due != null)
        Text(
          '${orgText(context, 'Due', 'Срок')}: ${orgDate(context, item.due!)}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
    ],
  );
}

class _Progress extends StatelessWidget {
  const _Progress({required this.item});
  final OrganizerItem item;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '${item.completedSteps}/${item.steps.length} ${orgText(context, 'steps', 'этапов')}',
      ),
      const SizedBox(height: 4),
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: FamiliarLinearProgress(
          key: Key('organizerProgress:${item.id}'),
          minHeight: 6,
          value: item.progress,
          semanticsLabel: orgText(
            context,
            'Completed steps',
            'Выполненные этапы',
          ),
        ),
      ),
    ],
  );
}

class _Steps extends StatelessWidget {
  const _Steps({required this.item});
  final OrganizerItem item;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final step in item.steps)
        FamiliarCheckboxTile(
          key: Key('organizerStep:${item.id}:${step.id}'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(step.title),
          value: step.done,
          controlAffinity: ListTileControlAffinity.leading,
          onChanged: (done) => context.read<OrganizerBloc>().add(
            OrganizerStepChanged(item.id, step.id, done ?? false),
          ),
        ),
    ],
  );
}

class OrganizerDetail extends StatelessWidget {
  const OrganizerDetail({required this.id, super.key});
  final String id;
  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<OrganizerBloc, OrganizerState>(
    builder: (context, state) {
      final item = state.find(id);
      if (item == null) {
        return _OrganizerPage(
          title: orgHeading(context),
          children: [
            Text(orgText(context, 'Item not found', 'Запись не найдена')),
          ],
        );
      }
      return _OrganizerPage(
        title: orgKind(context, item.kind),
        trailing: FamiliarIconButton(
          key: const Key('organizerEdit'),
          icon: const FamiliarIcon(FamiliarGlyph.editOutlined),
          tooltip: orgText(context, 'Edit demo item', 'Изменить демо-запись'),
          onPressed: () => _open(context, OrganizerEditor(item: item)),
        ),
        children: [
          Text(orgDemo(context), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          if (state.failed) _FailureNotice(),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  item.title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                _ItemMetadata(item: item),
                if (item.steps.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _Progress(item: item),
                  _Steps(item: item),
                ] else ...[
                  const SizedBox(height: 8),
                  FamiliarSelectField<OrganizerStatus>(
                    key: const Key('organizerDetailStatus'),
                    initialValue: item.status,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: orgText(context, 'Demo status', 'Демо-статус'),
                    ),
                    items: [
                      for (final status in OrganizerStatus.values)
                        FamiliarOption(
                          value: status,
                          child: Text(orgStatus(context, status)),
                        ),
                    ],
                    onChanged: (status) {
                      if (status != null) {
                        context.read<OrganizerBloc>().add(
                          OrganizerStatusChanged(id, status),
                        );
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  orgText(context, 'Notes', 'Заметки'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  item.notes.isEmpty
                      ? orgText(context, 'No notes', 'Нет заметок')
                      : item.notes,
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
                  orgText(context, 'Local history', 'Локальная история'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final entry in item.history.reversed)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '${orgDate(context, entry.at)} · ${orgChange(context, entry.change)}',
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

class OrganizerEditor extends StatefulWidget {
  const OrganizerEditor({this.item, super.key});
  final OrganizerItem? item;
  @override
  State<OrganizerEditor> createState() => _OrganizerEditorState();
}

class _OrganizerEditorState extends State<OrganizerEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title, _notes, _steps;
  late OrganizerKind _kind;
  late OrganizerStatus _status;
  late OrganizerPriority _priority;
  DateTime? _due;
  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _kind = item?.kind ?? OrganizerKind.personalTask;
    _status = item?.status ?? OrganizerStatus.planned;
    _priority = item?.priority ?? OrganizerPriority.normal;
    _due = item?.due;
    _title = TextEditingController(text: item?.title ?? '');
    _notes = TextEditingController(text: item?.notes ?? '');
    _steps = TextEditingController(
      text: item?.steps.map((step) => step.title).join('\n') ?? '',
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _steps.dispose();
    super.dispose();
  }

  OrganizerDraft _draft() => OrganizerDraft(
    kind: _kind,
    title: _title.text,
    priority: _priority,
    status: _status,
    due: _due,
    notes: _notes.text,
    stepTitles: _steps.text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(),
  );
  void _save() {
    final draft = _draft();
    if (!_form.currentState!.validate() || !draft.valid) return;
    final bloc = context.read<OrganizerBloc>();
    final item = widget.item;
    bloc.add(
      item == null ? OrganizerCreated(draft) : OrganizerEdited(item.id, draft),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => _OrganizerPage(
    title: widget.item == null
        ? orgText(context, 'Create demo item', 'Создать демо-запись')
        : orgText(context, 'Edit demo item', 'Изменить демо-запись'),
    children: [
      Text(orgDemo(context)),
      const SizedBox(height: 8),
      Form(
        key: _form,
        child: GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FamiliarSelectField<OrganizerKind>(
                key: const Key('organizerKind'),
                initialValue: _kind,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: orgText(context, 'Type', 'Тип'),
                ),
                items: [
                  for (final kind in OrganizerKind.values)
                    FamiliarOption(
                      value: kind,
                      child: Text(orgKind(context, kind)),
                    ),
                ],
                onChanged: widget.item != null
                    ? null
                    : (value) {
                        if (value != null) setState(() => _kind = value);
                      },
              ),
              const SizedBox(height: 8),
              Text(orgDescription(context, _kind)),
              const SizedBox(height: 8),
              FamiliarFormField(
                key: const Key('organizerTitle'),
                controller: _title,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: orgText(context, 'Title', 'Название'),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? orgText(context, 'Enter a title', 'Введи название')
                    : null,
              ),
              const SizedBox(height: 8),
              FamiliarSelectField<OrganizerPriority>(
                key: const Key('organizerPriority'),
                initialValue: _priority,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: orgText(context, 'Priority', 'Приоритет'),
                ),
                items: [
                  for (final priority in OrganizerPriority.values)
                    FamiliarOption(
                      value: priority,
                      child: Text(orgPriority(context, priority)),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _priority = value);
                },
              ),
              const SizedBox(height: 8),
              if (_steps.text.trim().isEmpty && _kind != OrganizerKind.goal)
                FamiliarSelectField<OrganizerStatus>(
                  key: const Key('organizerStatus'),
                  initialValue: _status,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: orgText(context, 'Status', 'Статус'),
                  ),
                  items: [
                    for (final status in OrganizerStatus.values)
                      FamiliarOption(
                        value: status,
                        child: Text(orgStatus(context, status)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _status = value);
                  },
                ),
              const SizedBox(height: 8),
              FamiliarFormField(
                key: const Key('organizerStepsInput'),
                controller: _steps,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: orgText(
                    context,
                    'Steps (one per line)',
                    'Этапы (по одному на строку)',
                  ),
                  helperText: orgText(
                    context,
                    'Status is derived from completed steps.',
                    'Статус рассчитывается по выполненным этапам.',
                  ),
                  helperMaxLines: 2,
                ),
                onChanged: (_) => setState(() {}),
                validator: (_) {
                  final titles = _draft().stepTitles;
                  if (_kind == OrganizerKind.goal && titles.isEmpty) {
                    return orgText(
                      context,
                      'A goal needs steps',
                      'Для цели нужны этапы',
                    );
                  }
                  if (titles.length > 20 ||
                      titles.any((title) => title.length > 120) ||
                      titles
                              .map((title) => title.toLowerCase())
                              .toSet()
                              .length !=
                          titles.length) {
                    return orgText(
                      context,
                      'Use up to 20 unique short steps',
                      'До 20 уникальных коротких этапов',
                    );
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              FamiliarFormField(
                key: const Key('organizerNotes'),
                controller: _notes,
                maxLength: 2000,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: orgText(context, 'Notes', 'Заметки'),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  FamiliarOutlinedButton.icon(
                    key: const Key('organizerDue'),
                    icon: const FamiliarIcon(
                      FamiliarGlyph.calendarTodayOutlined,
                    ),
                    label: Text(
                      _due == null
                          ? orgText(context, 'Choose due date', 'Выбрать срок')
                          : orgDate(context, _due!),
                    ),
                    onPressed: () async {
                      final now = DateTime.now();
                      final value = await showDatePicker(
                        context: context,
                        initialDate: _due ?? now,
                        firstDate: DateTime(now.year - 10),
                        lastDate: DateTime(now.year + 20, 12, 31),
                      );
                      if (mounted && value != null) {
                        setState(() => _due = value);
                      }
                    },
                  ),
                  if (_due != null)
                    FamiliarIconButton(
                      tooltip: orgText(
                        context,
                        'Clear due date',
                        'Убрать срок',
                      ),
                      onPressed: () => setState(() => _due = null),
                      icon: const FamiliarIcon(FamiliarGlyph.close),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              FamiliarFilledButton(
                key: const Key('organizerSave'),
                onPressed: _save,
                child: Text(
                  orgText(context, 'Save locally', 'Сохранить локально'),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
