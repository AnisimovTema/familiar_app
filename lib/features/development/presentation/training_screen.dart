import 'package:familiar/shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_fields.dart';
import '../../../shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../domain/development.dart';
import 'development_bloc.dart';
import 'development_labels.dart';
import 'development_navigation.dart';
import 'skill_screen.dart';

void openTraining(BuildContext context) =>
    pushDevelopmentRoute(context, const TrainingScreen());

class TrainingScreen extends StatelessWidget {
  const TrainingScreen({super.key});
  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<DevelopmentBloc, DevelopmentState>(
    builder: (context, state) => GlassFeaturePage(
      title: trainingHeading(context),
      trailing: FamiliarIconButton(
        key: const Key('trainingCreate'),
        icon: const FamiliarIcon(FamiliarGlyph.add),
        tooltip: devText(
          context,
          'Create training draft',
          'Создать задачу обучения',
        ),
        onPressed: () => pushDevelopmentRoute(context, const TrainingEditor()),
      ),
      children: [
        Text(
          developmentDemo(context),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        if (state.failed) const DevelopmentFailure(),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                devText(
                  context,
                  'Assistessa’s learning queue, separate from your personal tasks. Local status is not actual training progress.',
                  'Очередь развития Ассистессы отдельно от твоих личных задач. Локальный статус не означает реальное обучение.',
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final status in <TrainingStatus?>[
                    null,
                    ...TrainingStatus.values,
                  ])
                    FamiliarFilterChip(
                      key: Key('trainingFilter:${status?.name ?? 'all'}'),
                      label: Text(
                        status == null
                            ? devText(context, 'All', 'Все')
                            : '${trainingStatus(context, status)} · ${state.trainingCount(status)}',
                      ),
                      selected: state.trainingFilter == status,
                      onSelected: (_) => context.read<DevelopmentBloc>().add(
                        TrainingFilterChanged(status),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (state.visibleTraining.isEmpty)
          Text(
            devText(
              context,
              'No training for this filter.',
              'Нет обучения по этому фильтру.',
            ),
          ),
        for (final status in TrainingStatus.values)
          if (state.visibleTraining.any((entry) => entry.status == status)) ...[
            Text(
              trainingStatus(context, status),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in state.visibleTraining.where(
                      (item) => item.status == status,
                    ))
                      SizedBox(
                        width: width >= 560 && entry.title.length <= 52
                            ? (width - 8) / 2
                            : width,
                        child: GlassPanel(
                          padding: const EdgeInsets.all(12),
                          child: FamiliarTap(
                            key: Key('trainingItem:${entry.id}'),
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => pushDevelopmentRoute(
                              context,
                              TrainingDetail(id: entry.id),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        entry.title,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleMedium,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        entry.objective,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      if (entry.resultSkillId != null)
                                        Text(
                                          devText(
                                            context,
                                            'Linked skill draft/result',
                                            'Связанный скилл / результат',
                                          ),
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall,
                                        ),
                                    ],
                                  ),
                                ),
                                const FamiliarIcon(FamiliarGlyph.chevronRight),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
          ],
      ],
    ),
  );
}

class TrainingDetail extends StatelessWidget {
  const TrainingDetail({required this.id, super.key});
  final String id;
  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<DevelopmentBloc, DevelopmentState>(
    builder: (context, state) {
      final item = state.entry(id);
      if (item == null) {
        return GlassFeaturePage(
          title: trainingHeading(context),
          children: [
            Text(
              devText(
                context,
                'Training item unavailable',
                'Задача обучения недоступна',
              ),
            ),
          ],
        );
      }
      final linked = item.resultSkillId == null
          ? null
          : state.skill(item.resultSkillId!);
      final bloc = context.read<DevelopmentBloc>();
      return GlassFeaturePage(
        title: trainingHeading(context),
        trailing: FamiliarIconButton(
          key: const Key('trainingEdit'),
          icon: const FamiliarIcon(FamiliarGlyph.editOutlined),
          tooltip: devText(
            context,
            'Edit local learning plan',
            'Изменить локальный учебный план',
          ),
          onPressed:
              item.status == TrainingStatus.review ||
                  item.status == TrainingStatus.completed
              ? null
              : () => pushDevelopmentRoute(context, TrainingEditor(item: item)),
        ),
        children: [
          Text(
            developmentDemo(context),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          if (state.failed) const DevelopmentFailure(),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  item.title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(
                  trainingStatus(context, item.status),
                  key: const Key('trainingCurrentStatus'),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (item.status == TrainingStatus.planned)
                      FamiliarFilledButton(
                        key: const Key('trainingStart'),
                        onPressed: () => bloc.add(
                          TrainingTransitioned(id, TrainingStatus.inProgress),
                        ),
                        child: Text(
                          devText(context, 'Start locally', 'Начать локально'),
                        ),
                      ),
                    if (item.status == TrainingStatus.inProgress) ...[
                      FamiliarOutlinedButton(
                        key: const Key('trainingPause'),
                        onPressed: () => bloc.add(
                          TrainingTransitioned(id, TrainingStatus.paused),
                        ),
                        child: Text(
                          devText(context, 'Pause locally', 'Пауза локально'),
                        ),
                      ),
                      FamiliarFilledButton(
                        key: const Key('trainingSubmit'),
                        onPressed: () => bloc.add(
                          TrainingTransitioned(id, TrainingStatus.review),
                        ),
                        child: Text(
                          devText(
                            context,
                            'Submit for review',
                            'Передать на проверку',
                          ),
                        ),
                      ),
                    ],
                    if (item.status == TrainingStatus.paused)
                      FamiliarFilledButton(
                        key: const Key('trainingResume'),
                        onPressed: () => bloc.add(
                          TrainingTransitioned(id, TrainingStatus.inProgress),
                        ),
                        child: Text(
                          devText(
                            context,
                            'Resume locally',
                            'Продолжить локально',
                          ),
                        ),
                      ),
                    if (item.status == TrainingStatus.review) ...[
                      FamiliarOutlinedButton(
                        key: const Key('trainingReturn'),
                        onPressed: () => bloc.add(
                          TrainingTransitioned(id, TrainingStatus.inProgress),
                        ),
                        child: Text(
                          devText(
                            context,
                            'Return for revision',
                            'Вернуть на доработку',
                          ),
                        ),
                      ),
                      FamiliarFilledButton(
                        key: const Key('trainingComplete'),
                        onPressed: () => bloc.add(
                          TrainingTransitioned(id, TrainingStatus.completed),
                        ),
                        child: Text(
                          devText(
                            context,
                            'Accept training locally',
                            'Принять обучение локально',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  devText(
                    context,
                    'Review needs practice, checks and results. Accepting training never approves or activates its linked skill.',
                    'Для проверки нужны практика, критерии и результат. Приёмка обучения никогда не одобряет и не активирует связанный скилл.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _TrainingField(
            label: devText(context, 'Objective', 'Цель обучения'),
            value: item.objective,
          ),
          const SizedBox(height: 8),
          _TrainingField(
            label: devText(context, 'Materials', 'Материалы'),
            value: item.materials,
          ),
          const SizedBox(height: 8),
          _TrainingField(
            label: devText(context, 'Practice', 'Практика'),
            value: item.practice,
          ),
          const SizedBox(height: 8),
          _TrainingField(
            label: devText(context, 'Checks', 'Критерии проверки'),
            value: item.check,
          ),
          const SizedBox(height: 8),
          _TrainingField(
            label: devText(context, 'Results', 'Результаты'),
            value: item.results,
          ),
          const SizedBox(height: 8),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  devText(
                    context,
                    'Linked result skill',
                    'Связанный скилл результата',
                  ),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (linked == null)
                  Text(
                    devText(
                      context,
                      'No linked skill',
                      'Нет связанного скилла',
                    ),
                  )
                else
                  FamiliarTile(
                    key: const Key('trainingLinkedSkill'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(linked.title),
                    subtitle: Text(skillStatus(context, linked.status)),
                    trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                    onTap: () => openSkillDetail(context, linked.id),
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
                  devText(context, 'Local history', 'Локальная история'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final change in item.history.reversed)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '${devDate(context, change.at)} · ${trainingChange(context, change.change)}',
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

class _TrainingField extends StatelessWidget {
  const _TrainingField({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => GlassPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          value.isEmpty
              ? devText(context, 'Not specified', 'Не указано')
              : value,
        ),
      ],
    ),
  );
}

class TrainingEditor extends StatefulWidget {
  const TrainingEditor({this.item, super.key});
  final TrainingRecord? item;
  @override
  State<TrainingEditor> createState() => _TrainingEditorState();
}

class _TrainingEditorState extends State<TrainingEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title,
      _objective,
      _materials,
      _practice,
      _check,
      _results;
  String? _resultId;
  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _title = TextEditingController(text: item?.title ?? '');
    _objective = TextEditingController(text: item?.objective ?? '');
    _materials = TextEditingController(text: item?.materials ?? '');
    _practice = TextEditingController(text: item?.practice ?? '');
    _check = TextEditingController(text: item?.check ?? '');
    _results = TextEditingController(text: item?.results ?? '');
    _resultId = item?.resultSkillId;
  }

  @override
  void dispose() {
    _title.dispose();
    _objective.dispose();
    _materials.dispose();
    _practice.dispose();
    _check.dispose();
    _results.dispose();
    super.dispose();
  }

  void _save() {
    final draft = TrainingDraft(
      title: _title.text,
      objective: _objective.text,
      materials: _materials.text,
      practice: _practice.text,
      check: _check.text,
      results: _results.text,
      resultSkillId: _resultId,
    );
    if (!_form.currentState!.validate() || !draft.valid) return;
    final bloc = context.read<DevelopmentBloc>(), item = widget.item;
    bloc.add(
      item == null ? TrainingCreated(draft) : TrainingEdited(item.id, draft),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<DevelopmentBloc, DevelopmentState>(
        builder: (context, state) => GlassFeaturePage(
          title: widget.item == null
              ? devText(
                  context,
                  'Create training draft',
                  'Создать задачу обучения',
                )
              : devText(context, 'Edit learning plan', 'Изменить учебный план'),
          children: [
            Text(developmentDemo(context)),
            const SizedBox(height: 8),
            Form(
              key: _form,
              child: GlassPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FamiliarFormField(
                      key: const Key('trainingTitle'),
                      controller: _title,
                      maxLength: 120,
                      decoration: InputDecoration(
                        labelText: devText(context, 'Title', 'Название'),
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? devText(context, 'Enter a title', 'Введи название')
                          : null,
                    ),
                    const SizedBox(height: 8),
                    _TrainingInput(
                      key: const Key('trainingObjective'),
                      controller: _objective,
                      label: devText(
                        context,
                        'Learning objective',
                        'Цель обучения',
                      ),
                      requiredField: true,
                    ),
                    const SizedBox(height: 8),
                    _TrainingInput(
                      key: const Key('trainingMaterials'),
                      controller: _materials,
                      label: devText(context, 'Materials', 'Материалы'),
                    ),
                    const SizedBox(height: 8),
                    _TrainingInput(
                      key: const Key('trainingPractice'),
                      controller: _practice,
                      label: devText(context, 'Practice', 'Практика'),
                    ),
                    const SizedBox(height: 8),
                    _TrainingInput(
                      key: const Key('trainingCheck'),
                      controller: _check,
                      label: devText(context, 'Checks', 'Критерии проверки'),
                    ),
                    const SizedBox(height: 8),
                    _TrainingInput(
                      key: const Key('trainingResults'),
                      controller: _results,
                      label: devText(context, 'Results', 'Результаты'),
                    ),
                    const SizedBox(height: 8),
                    FamiliarSelectField<String>(
                      key: const Key('trainingResultSkill'),
                      initialValue: _resultId ?? '',
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: devText(
                          context,
                          'Optional result skill',
                          'Скилл результата (необязательно)',
                        ),
                      ),
                      items: [
                        FamiliarOption(
                          value: '',
                          child: Text(
                            devText(
                              context,
                              'No linked skill',
                              'Нет связанного скилла',
                            ),
                          ),
                        ),
                        for (final skill in state.skills.where(
                          (skill) => !skill.archived || skill.id == _resultId,
                        ))
                          FamiliarOption(
                            value: skill.id,
                            child: Text(
                              skill.title,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(
                        () => _resultId = value == null || value.isEmpty
                            ? null
                            : value,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FamiliarFilledButton(
                      key: const Key('trainingSave'),
                      onPressed: _save,
                      child: Text(
                        devText(
                          context,
                          'Save plan locally',
                          'Сохранить план локально',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
}

class _TrainingInput extends StatelessWidget {
  const _TrainingInput({
    required this.controller,
    required this.label,
    this.requiredField = false,
    super.key,
  });
  final TextEditingController controller;
  final String label;
  final bool requiredField;
  @override
  Widget build(BuildContext context) => FamiliarFormField(
    controller: controller,
    maxLength: 2000,
    maxLines: 3,
    decoration: InputDecoration(labelText: label),
    validator: (value) =>
        requiredField && (value == null || value.trim().isEmpty)
        ? devText(context, 'Enter an objective', 'Введи цель обучения')
        : null,
  );
}
