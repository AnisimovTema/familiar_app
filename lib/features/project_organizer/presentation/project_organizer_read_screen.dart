import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../../auth/presentation/auth_bloc.dart';
import '../domain/project_organizer_read.dart';
import 'project_organizer_read_bloc.dart';

void openProjectOrganizerFixture(
  BuildContext context,
  ProjectOrganizerReadBloc bloc,
  AuthBloc? auth,
) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: auth == null
            ? const ProjectOrganizerReadScreen()
            : BlocProvider.value(
                value: auth,
                child: BlocBuilder<AuthBloc, AuthState>(
                  builder: (_, state) => state.stage == AuthStage.unlocked
                      ? const ProjectOrganizerReadScreen()
                      : const SizedBox.shrink(),
                ),
              ),
      ),
    ),
  );
}

String _t(BuildContext c, String en, String ru) =>
    Localizations.localeOf(c).languageCode == 'ru' ? ru : en;
String _status(BuildContext c, ProjectOrganizerStatus status) =>
    switch (status) {
      ProjectOrganizerStatus.active => _t(c, 'Active', 'Активна'),
      ProjectOrganizerStatus.paused => _t(c, 'Paused', 'На паузе'),
      ProjectOrganizerStatus.todo => _t(c, 'To do', 'Запланировано'),
      ProjectOrganizerStatus.doing => _t(c, 'In progress', 'В работе'),
      ProjectOrganizerStatus.blocked => _t(c, 'Blocked', 'Заблокировано'),
      ProjectOrganizerStatus.done => _t(c, 'Done', 'Завершено'),
      ProjectOrganizerStatus.cancelled => _t(c, 'Cancelled', 'Отменено'),
    };
String _assignee(BuildContext c, ProjectOrganizerAssignee assignee) =>
    assignee == ProjectOrganizerAssignee.user
    ? _t(c, 'You', 'Ты')
    : _t(c, 'Assistessa', 'Ассистесса');

class ProjectOrganizerReadScreen extends StatefulWidget {
  const ProjectOrganizerReadScreen({super.key});
  @override
  State<ProjectOrganizerReadScreen> createState() =>
      _ProjectOrganizerReadScreenState();
}

class _ProjectOrganizerReadScreenState
    extends State<ProjectOrganizerReadScreen> {
  late final ProjectOrganizerReadBloc _bloc;
  final _expanded = <ProjectOrganizerKey>{};
  @override
  void initState() {
    super.initState();
    _bloc = context.read<ProjectOrganizerReadBloc>();
    final auth = context.read<AuthBloc?>();
    if (auth == null ||
        _bloc.bindAppSession(
          auth.state.stage == AuthStage.unlocked
              ? auth.state.session?.id
              : null,
        )) {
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
  ) => BlocBuilder<ProjectOrganizerReadBloc, ProjectOrganizerReadState>(
    builder: (context, state) => GlassFeaturePage(
      title: _t(context, 'Project organizer', 'Органайзер проекта'),
      trailing: IconButton(
        key: const Key('projectOrganizerRefresh'),
        tooltip: _t(context, 'Refresh', 'Обновить'),
        icon: const Icon(Icons.refresh),
        onPressed: () {
          setState(_expanded.clear);
          _bloc.refresh();
        },
      ),
      children: [
        Text(
          _t(
            context,
            'Isolated Core fixture • read only',
            'Изолированный контур Core • только чтение',
          ),
          key: const Key('projectOrganizerReadLabel'),
          style: Theme.of(context).textTheme.labelMedium,
        ),
        const SizedBox(height: 8),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _t(
                  context,
                  'Exact project #${_bloc.scope.projectId}',
                  'Только проект №${_bloc.scope.projectId}',
                ),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                _t(
                  context,
                  'Owner-issued scope only. No create, edit, assignment changes, execution or calendar access.',
                  'Только выданная владельцем область. Создание, редактирование, смена исполнителя, выполнение и календарь недоступны.',
                ),
                key: const Key('projectOrganizerReadOnly'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (state.revoked)
          GlassPanel(
            child: Text(
              _t(
                context,
                'Access to this project scope is unavailable.',
                'Доступ к этой области проекта недоступен.',
              ),
              key: const Key('projectOrganizerRevoked'),
            ),
          )
        else
          for (final kind in ProjectOrganizerReadBloc.topKinds) ...[
            _group(context, state, kind),
            const SizedBox(height: 8),
          ],
      ],
    ),
  );
  Widget _group(
    BuildContext context,
    ProjectOrganizerReadState state,
    ProjectOrganizerKind kind,
  ) {
    final collection = state.collection(kind);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                kind == ProjectOrganizerKind.goal
                    ? _t(context, 'Goals', 'Цели')
                    : _t(
                        context,
                        'Tasks and assignments',
                        'Задачи и поручения',
                      ),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final owner in <ProjectOrganizerAssignee?>[
                    null,
                    ...ProjectOrganizerAssignee.values,
                  ])
                    FilterChip(
                      key: Key(
                        'projectOrganizerFilter:${kind.name}:${owner?.name ?? 'all'}',
                      ),
                      label: Text(
                        owner == null
                            ? _t(context, 'All', 'Все')
                            : _assignee(context, owner),
                      ),
                      selected: collection.assignee == owner,
                      onSelected: (_) {
                        setState(
                          () =>
                              _expanded.removeWhere((key) => key.kind == kind),
                        );
                        _bloc.setAssignee(kind, owner);
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (collection.stage == ProjectOrganizerStage.error)
          Text(
            _t(
              context,
              'Could not load a verified snapshot. Refresh.',
              'Не удалось получить проверенный снимок. Обновите.',
            ),
            key: Key('projectOrganizerError:${kind.name}'),
          )
        else if (collection.stage == ProjectOrganizerStage.loading ||
            collection.stage == ProjectOrganizerStage.idle)
          const Center(child: CircularProgressIndicator())
        else if (collection.items.isEmpty)
          Text(
            _t(
              context,
              'No records in this view.',
              'В этой выборке нет записей.',
            ),
            key: Key('projectOrganizerEmpty:${kind.name}'),
          )
        else
          for (final owner in ProjectOrganizerAssignee.values)
            if (collection.items.any((row) => row.assignee == owner)) ...[
              Text(
                kind == ProjectOrganizerKind.goal
                    ? (owner == ProjectOrganizerAssignee.user
                          ? _t(context, 'Your goals', 'Твои цели')
                          : _t(
                              context,
                              'Assistessa goal assignments',
                              'Цели-поручения Ассистессы',
                            ))
                    : (owner == ProjectOrganizerAssignee.user
                          ? _t(context, 'Your tasks', 'Твои задачи')
                          : _t(
                              context,
                              'Assistessa assignments',
                              'Поручения Ассистессе',
                            )),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              for (final row in collection.items.where(
                (row) => row.assignee == owner,
              )) ...[
                _row(context, row, state.details[row.key]),
                const SizedBox(height: 8),
              ],
            ],
        if (collection.stage == ProjectOrganizerStage.paging)
          const Center(child: CircularProgressIndicator()),
        if (collection.stage == ProjectOrganizerStage.ready &&
            collection.nextCursor != null &&
            collection.items.length < ProjectOrganizerReadBloc.maxVisible)
          TextButton(
            key: Key('projectOrganizerMore:${kind.name}'),
            onPressed: () => _bloc.more(kind),
            child: Text(_t(context, 'Show more', 'Показать больше')),
          ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    ProjectOrganizerRecord row,
    ProjectOrganizerDetail? detail,
  ) {
    final expanded = _expanded.contains(row.key);
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            expanded: expanded,
            child: ListTile(
              key: Key('projectOrganizerRow:${row.ref}'),
              contentPadding: EdgeInsets.zero,
              title: Text(row.title),
              subtitle: Text(
                '${_status(context, row.status)} · ${_assignee(context, row.assignee!)}',
              ),
              trailing: Icon(expanded ? Icons.expand_less : Icons.expand_more),
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  if (!_expanded.remove(row.key)) _expanded.add(row.key);
                });
                if (_expanded.contains(row.key)) _bloc.loadDetail(row.key);
              },
            ),
          ),
          _ProgressView(
            progress: row.progress!,
            key: Key('projectOrganizerProgress:${row.ref}'),
          ),
          if (expanded) ...[
            const SizedBox(height: 8),
            const Divider(height: 8),
            const SizedBox(height: 4),
            _details(context, row, detail),
          ],
        ],
      ),
    );
  }

  Widget _details(
    BuildContext context,
    ProjectOrganizerRecord row,
    ProjectOrganizerDetail? detail,
  ) {
    if (detail == null || detail.stage == ProjectOrganizerStage.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (detail.stage == ProjectOrganizerStage.error) {
      return Text(
        _t(
          context,
          'Could not verify detail. Refresh.',
          'Не удалось проверить детали. Обновите.',
        ),
      );
    }
    final item = detail.item;
    if (item == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(item.ref, style: Theme.of(context).textTheme.labelSmall),
        Text(
          _t(
            context,
            'Created by owner · revision ${item.revision}',
            'Создано владельцем · ревизия ${item.revision}',
          ),
          style: Theme.of(context).textTheme.labelMedium,
        ),
        const SizedBox(height: 8),
        Text(
          row.kind == ProjectOrganizerKind.goal
              ? _t(context, 'Tasks in this goal', 'Задачи этой цели')
              : _t(context, 'Subtasks', 'Подзадачи'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        if (detail.children.isEmpty)
          Text(_t(context, 'No child records.', 'Дочерних записей нет.')),
        for (final child in detail.children)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  child.title,
                  key: Key('projectOrganizerChild:${child.ref}'),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                Text(
                  child.kind == ProjectOrganizerKind.subtask
                      ? _t(
                          context,
                          '${_status(context, child.status)} · inherited: ${_assignee(context, child.inheritedAssignee!)}',
                          '${_status(context, child.status)} · наследуется: ${_assignee(context, child.inheritedAssignee!)}',
                        )
                      : '${_status(context, child.status)} · ${_assignee(context, child.assignee!)}',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                if (child.progress != null)
                  _ProgressView(progress: child.progress!),
              ],
            ),
          ),
        if (detail.stage == ProjectOrganizerStage.paging)
          const Center(child: CircularProgressIndicator()),
        if (detail.stage == ProjectOrganizerStage.ready &&
            detail.nextCursor != null &&
            detail.children.length < ProjectOrganizerReadBloc.maxVisible)
          TextButton(
            key: Key('projectOrganizerMoreChildren:${row.ref}'),
            onPressed: () => _bloc.moreChildren(row.key),
            child: Text(_t(context, 'Show more', 'Показать больше')),
          ),
      ],
    );
  }
}

class _ProgressView extends StatelessWidget {
  const _ProgressView({required this.progress, super.key});
  final ProjectOrganizerProgress progress;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        _t(
          context,
          '${progress.done}/${progress.included} completed · ${progress.cancelled} cancelled',
          '${progress.done}/${progress.included} завершено · ${progress.cancelled} отменено',
        ),
        style: Theme.of(context).textTheme.labelMedium,
      ),
      const SizedBox(height: 4),
      LinearProgressIndicator(
        value: progress.ratio,
        borderRadius: BorderRadius.circular(8),
        semanticsLabel: _t(
          context,
          'Child progress snapshot',
          'Снимок прогресса дочерних записей',
        ),
        semanticsValue: '${progress.percent}%',
      ),
    ],
  );
}
