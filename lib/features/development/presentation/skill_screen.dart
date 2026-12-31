import 'package:familiar/shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_fields.dart';
import '../../../shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../data/demo_development_repository.dart';
import '../domain/development.dart';
import 'development_bloc.dart';
import 'development_labels.dart';
import 'development_navigation.dart';
import 'skill_syntax_controller.dart';

void openSkills(BuildContext context) =>
    pushDevelopmentRoute(context, const SkillsScreen());
void openSkillDetail(BuildContext context, String id) =>
    pushDevelopmentRoute(context, SkillDetailScreen(id: id));

class SkillsScreen extends StatelessWidget {
  const SkillsScreen({super.key});
  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<DevelopmentBloc, DevelopmentState>(
    builder: (context, state) => GlassFeaturePage(
      title: skillsHeading(context),
      trailing: FamiliarIconButton(
        key: const Key('skillImport'),
        icon: const FamiliarIcon(FamiliarGlyph.add),
        tooltip: devText(
          context,
          'Import text draft',
          'Импорт черновика текстом',
        ),
        onPressed: () => pushDevelopmentRoute(context, const SkillEditor()),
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
                  'Reusable instructions: workflow, tools, constraints and result checks.',
                  'Переиспользуемые инструкции: алгоритм, инструменты, ограничения и проверка результата.',
                ),
              ),
              const SizedBox(height: 8),
              FamiliarSwitchTile(
                key: const Key('skillArchivedFilter'),
                contentPadding: EdgeInsets.zero,
                title: Text(devText(context, 'Archived only', 'Только архив')),
                value: state.archivedOnly,
                onChanged: (value) => context.read<DevelopmentBloc>().add(
                  SkillArchiveFilterChanged(value),
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final status in <SkillStatus?>[
                    null,
                    ...SkillStatus.values,
                  ])
                    FamiliarFilterChip(
                      key: Key('skillFilter:${status?.name ?? 'all'}'),
                      label: Text(
                        status == null
                            ? devText(context, 'All', 'Все')
                            : '${skillStatus(context, status)} · ${state.archivedOnly ? state.skills.where((item) => item.archived && item.status == status).length : state.skillCount(status)}',
                      ),
                      selected: state.skillFilter == status,
                      onSelected: (_) => context.read<DevelopmentBloc>().add(
                        SkillFilterChanged(status),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (state.visibleSkills.isEmpty)
          Text(
            devText(
              context,
              'No skills for this filter.',
              'Нет скиллов по этому фильтру.',
            ),
          ),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in state.visibleSkills)
                  SizedBox(
                    width: width >= 560 && item.title.length <= 52
                        ? (width - 8) / 2
                        : width,
                    child: GlassPanel(
                      padding: const EdgeInsets.all(12),
                      child: FamiliarTap(
                        key: Key('skillItem:${item.id}'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => openSkillDetail(context, item.id),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  _SkillMetadata(item: item),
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
      ],
    ),
  );
}

class _SkillMetadata extends StatelessWidget {
  const _SkillMetadata({required this.item});
  final SkillRecord item;
  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${skillStatus(context, item.status)} · v${item.current.number}',
          style: style,
        ),
        Text(
          '${devText(context, 'Author', 'Автор')}: ${authorLabel(context, item.originalAuthor)}',
          style: style,
        ),
        Text(
          devText(
            context,
            'Demo uses: ${item.usageCount}',
            'Демо-использований: ${item.usageCount}',
          ),
          style: style,
        ),
        Text(
          item.lastUsed == null
              ? devText(
                  context,
                  'Never used in fixture',
                  'В примере не использовался',
                )
              : '${devText(context, 'Last sample use', 'Последнее демо-использование')}: ${devDate(context, item.lastUsed!)}',
          style: style,
        ),
        if (item.archived)
          Text(
            devText(context, 'Archived locally', 'В локальном архиве'),
            style: style,
          ),
      ],
    );
  }
}

class SkillDetailScreen extends StatelessWidget {
  const SkillDetailScreen({required this.id, super.key});
  final String id;

  Future<void> _review(
    BuildContext context,
    SkillRecord item,
    bool approve,
  ) async {
    final bloc = context.read<DevelopmentBloc>();
    final version = item.current;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => FamiliarDialog(
        title: Text(
          approve
              ? devText(
                  context,
                  'Approve version v${version.number} locally?',
                  'Одобрить версию v${version.number} локально?',
                )
              : devText(
                  context,
                  'Reject version v${version.number} locally?',
                  'Отклонить версию v${version.number} локально?',
                ),
        ),
        content: Text(
          devText(
            context,
            'Only local review metadata changes; no skill is activated or executed.',
            'Изменится только локальный статус проверки; скилл не активируется и не выполняется.',
          ),
        ),
        actions: [
          FamiliarTextButton(
            key: const Key('skillReviewCancel'),
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(devText(context, 'Cancel', 'Отмена')),
          ),
          FamiliarFilledButton(
            key: const Key('skillReviewConfirm'),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(
              approve
                  ? devText(context, 'Approve locally', 'Одобрить локально')
                  : devText(context, 'Reject locally', 'Отклонить локально'),
            ),
          ),
        ],
      ),
    );
    if (context.mounted && accepted == true) {
      bloc.add(
        SkillReviewDecided(
          item.id,
          version.id,
          approve: approve,
          note: approve
              ? devText(
                  context,
                  'Local demo approval',
                  'Локальное демо-одобрение',
                )
              : devText(
                  context,
                  'Local demo rejection',
                  'Локальное демо-отклонение',
                ),
        ),
      );
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<DevelopmentBloc, DevelopmentState>(
    builder: (context, state) {
      final item = state.skill(id);
      if (item == null) {
        return GlassFeaturePage(
          title: skillsHeading(context),
          children: [
            Text(devText(context, 'Skill unavailable', 'Скилл недоступен')),
          ],
        );
      }
      final bloc = context.read<DevelopmentBloc>();
      final current = item.current;
      return GlassFeaturePage(
        title: skillsHeading(context),
        trailing: FamiliarIconButton(
          key: const Key('skillEdit'),
          icon: const FamiliarIcon(FamiliarGlyph.editOutlined),
          tooltip: devText(
            context,
            'Create new draft version',
            'Создать новый черновик версии',
          ),
          onPressed: item.archived
              ? null
              : () => pushDevelopmentRoute(context, SkillEditor(item: item)),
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
                const SizedBox(height: 8),
                _SkillMetadata(item: item),
                if (item.approvedVersionId != null &&
                    !item.currentLocallyApproved)
                  Text(
                    item.current.id == item.approvedVersionId
                        ? devText(
                            context,
                            'The approved version is retained in history; the skill is disabled.',
                            'Одобренная версия сохранена в истории; скилл отключён.',
                          )
                        : devText(
                            context,
                            'An older approved version is historical only; this draft is not approved.',
                            'Прежняя одобренная версия хранится в истории; текущий черновик не одобрен.',
                          ),
                  ),
                const SizedBox(height: 8),
                Text(
                  '${devText(context, 'Current version', 'Текущая версия')}: v${current.number} · ${versionReview(context, current.review)}',
                ),
                Text(
                  '${devText(context, 'Version author', 'Автор версии')}: ${authorLabel(context, current.author)}',
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (item.status == SkillStatus.planned && !item.archived)
                      FamiliarOutlinedButton(
                        key: const Key('skillStartLearning'),
                        onPressed: () => bloc.add(SkillLearningStarted(id)),
                        child: Text(
                          devText(
                            context,
                            'Start learning locally',
                            'Начать изучение локально',
                          ),
                        ),
                      ),
                    if ((item.status == SkillStatus.planned ||
                            item.status == SkillStatus.learning) &&
                        current.review == SkillVersionReview.draft &&
                        !item.archived)
                      FamiliarFilledButton(
                        key: const Key('skillSubmitReview'),
                        onPressed: () =>
                            bloc.add(SkillReviewSubmitted(id, current.id)),
                        child: Text(
                          devText(
                            context,
                            'Submit for review',
                            'Передать на проверку',
                          ),
                        ),
                      ),
                    if (item.status == SkillStatus.review &&
                        !item.archived) ...[
                      FamiliarFilledButton(
                        key: const Key('skillApprove'),
                        onPressed: () => _review(context, item, true),
                        child: Text(
                          devText(
                            context,
                            'Approve locally',
                            'Одобрить локально',
                          ),
                        ),
                      ),
                      FamiliarOutlinedButton(
                        key: const Key('skillReject'),
                        onPressed: () => _review(context, item, false),
                        child: Text(
                          devText(
                            context,
                            'Reject locally',
                            'Отклонить локально',
                          ),
                        ),
                      ),
                    ],
                    if (item.status != SkillStatus.disabled)
                      FamiliarOutlinedButton(
                        key: const Key('skillDisable'),
                        onPressed: () => bloc.add(SkillDisabled(id)),
                        child: Text(
                          devText(
                            context,
                            'Disable locally',
                            'Отключить локально',
                          ),
                        ),
                      ),
                    if (item.status == SkillStatus.disabled && !item.archived)
                      FamiliarOutlinedButton(
                        key: const Key('skillArchive'),
                        onPressed: () => bloc.add(SkillArchived(id)),
                        child: Text(
                          devText(
                            context,
                            'Archive locally',
                            'В архив локально',
                          ),
                        ),
                      ),
                    if (item.archived)
                      FamiliarOutlinedButton(
                        key: const Key('skillRestore'),
                        onPressed: () => bloc.add(SkillRestored(id)),
                        child: Text(
                          devText(
                            context,
                            'Restore disabled',
                            'Вернуть отключённым',
                          ),
                        ),
                      ),
                    FamiliarOutlinedButton(
                      key: const Key('skillExport'),
                      onPressed: () => pushDevelopmentRoute(
                        context,
                        SkillExportScreen(
                          document: item.exportVersion(current.id),
                        ),
                      ),
                      child: Text(
                        devText(
                          context,
                          'Share / export preview',
                          'Поделиться / предпросмотр экспорта',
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
                  devText(context, 'Current instruction', 'Текущая инструкция'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                SelectableText(
                  current.text,
                  style: const TextStyle(fontFamily: 'monospace'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  devText(context, 'Version history', 'История версий'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final version in item.versions.reversed)
                  FamiliarTile(
                    key: Key('skillVersion:${version.id}'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'v${version.number} · ${versionReview(context, version.review)}',
                    ),
                    subtitle: Text(
                      '${authorLabel(context, version.author)} · ${devDate(context, version.createdAt)}',
                    ),
                    trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                    onTap: () => pushDevelopmentRoute(
                      context,
                      SkillVersionScreen(skillId: id, versionId: version.id),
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

class SkillVersionScreen extends StatelessWidget {
  const SkillVersionScreen({
    required this.skillId,
    required this.versionId,
    super.key,
  });
  final String skillId, versionId;
  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<DevelopmentBloc, DevelopmentState>(
    builder: (context, state) {
      final item = state.skill(skillId);
      final versions = item?.versions.where(
        (version) => version.id == versionId,
      );
      if (item == null || versions == null || versions.isEmpty) {
        return GlassFeaturePage(
          title: skillsHeading(context),
          children: [
            Text(devText(context, 'Version unavailable', 'Версия недоступна')),
          ],
        );
      }
      final version = versions.single;
      return GlassFeaturePage(
        title: 'v${version.number}',
        children: [
          Text(developmentDemo(context)),
          const SizedBox(height: 8),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(item.title, style: Theme.of(context).textTheme.titleLarge),
                Text(versionReview(context, version.review)),
                Text(
                  '${devText(context, 'Version author', 'Автор версии')}: ${authorLabel(context, version.author)}',
                ),
                Text(
                  '${devText(context, 'Created', 'Создана')}: ${devDate(context, version.createdAt)}',
                ),
                if (version.note.isNotEmpty) Text(version.note),
                if (version.reviewedBy != null)
                  Text(
                    '${devText(context, 'Reviewer', 'Проверил')}: ${authorLabel(context, version.reviewedBy!)}',
                  ),
                if (version.reviewedAt != null)
                  Text(
                    '${devText(context, 'Reviewed', 'Проверена')}: ${devDate(context, version.reviewedAt!)}',
                  ),
                if (version.reviewNote?.isNotEmpty == true)
                  Text(version.reviewNote!),
                const SizedBox(height: 8),
                SelectableText(
                  version.text,
                  style: const TextStyle(fontFamily: 'monospace'),
                ),
                const SizedBox(height: 8),
                FamiliarOutlinedButton(
                  key: const Key('skillVersionExport'),
                  onPressed: () => pushDevelopmentRoute(
                    context,
                    SkillExportScreen(document: item.exportVersion(version.id)),
                  ),
                  child: Text(
                    devText(
                      context,
                      'Share / export preview',
                      'Поделиться / предпросмотр экспорта',
                    ),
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

class SkillExportScreen extends StatelessWidget {
  const SkillExportScreen({required this.document, super.key});
  final SkillExportDocument document;
  @override
  Widget build(BuildContext context) => GlassFeaturePage(
    title: devText(context, 'Local text export', 'Локальный экспорт текста'),
    children: [
      Text(
        devText(
          context,
          'Exact selected fixture version. Native Share Sheet and file export are not connected; nothing is sent externally.',
          'Точный текст выбранной демо-версии. Системное меню «Поделиться» и выгрузка файла не подключены; ничего не отправляется.',
        ),
      ),
      const SizedBox(height: 8),
      GlassPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${document.title} · ${document.versionId}'),
            const SizedBox(height: 8),
            SelectableText(
              document.text,
              key: const Key('skillExportText'),
              style: const TextStyle(fontFamily: 'monospace'),
            ),
            const SizedBox(height: 8),
            FamiliarOutlinedButton(
              key: const Key('skillCopyText'),
              onPressed: () async {
                try {
                  await Clipboard.setData(ClipboardData(text: document.text));
                } on PlatformException {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      FamiliarSnackBar(
                        content: Text(
                          devText(
                            context,
                            'Could not copy; select the text to copy manually.',
                            'Не удалось скопировать; выдели текст вручную.',
                          ),
                        ),
                      ),
                    );
                  }
                  return;
                }
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    FamiliarSnackBar(
                      content: Text(
                        devText(
                          context,
                          'Demo text copied locally',
                          'Демо-текст скопирован локально',
                        ),
                      ),
                    ),
                  );
                }
              },
              child: Text(
                devText(
                  context,
                  'Copy exact text locally',
                  'Скопировать точный текст локально',
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class SkillEditor extends StatefulWidget {
  const SkillEditor({this.item, super.key});
  final SkillRecord? item;
  @override
  State<SkillEditor> createState() => _SkillEditorState();
}

class _SkillEditorState extends State<SkillEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title, _other, _note;
  late final SkillSyntaxController _instruction;
  SkillAuthorKind _author = SkillAuthorKind.owner;
  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.item?.title ?? '');
    _instruction = SkillSyntaxController(text: widget.item?.current.text ?? '');
    _other = TextEditingController();
    _note = TextEditingController();
  }

  @override
  void dispose() {
    _title.dispose();
    _instruction.dispose();
    _other.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    final draft = SkillDraft(
      title: _title.text,
      text: _instruction.text,
      author: SkillAuthor(
        _author,
        otherName: _author == SkillAuthorKind.other ? _other.text.trim() : null,
      ),
      note: _note.text,
    );
    if (!_form.currentState!.validate() || !draft.valid) return;
    final bloc = context.read<DevelopmentBloc>(), item = widget.item;
    bloc.add(
      item == null ? SkillImported(draft) : SkillRevisionSaved(item.id, draft),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => GlassFeaturePage(
    title: widget.item == null
        ? devText(context, 'Import text draft', 'Импорт черновика текстом')
        : devText(
            context,
            'Create new draft version',
            'Создать новую версию-черновик',
          ),
    children: [
      Text(
        devText(
          context,
          'Paste instruction text or load a local fixture. No file-picker or native share integration yet. A draft never activates a skill.',
          'Вставь текст инструкции или загрузи локальный пример. Выбор файла и системный импорт пока не подключены. Черновик не активирует скилл.',
        ),
      ),
      const SizedBox(height: 8),
      Form(
        key: _form,
        child: GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FamiliarFormField(
                key: const Key('skillTitle'),
                controller: _title,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: devText(context, 'Title', 'Название'),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? devText(context, 'Enter a title', 'Введи название')
                    : null,
              ),
              const SizedBox(height: 8),
              FamiliarSelectField<SkillAuthorKind>(
                key: const Key('skillAuthor'),
                initialValue: _author,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: devText(context, 'Version author', 'Автор версии'),
                ),
                items: [
                  for (final author in SkillAuthorKind.values)
                    FamiliarOption(
                      value: author,
                      child: Text(authorKind(context, author)),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _author = value);
                },
              ),
              if (_author == SkillAuthorKind.other) ...[
                const SizedBox(height: 8),
                FamiliarFormField(
                  key: const Key('skillOtherAuthor'),
                  controller: _other,
                  maxLength: 60,
                  decoration: InputDecoration(
                    labelText: devText(context, 'Author label', 'Имя автора'),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? devText(
                          context,
                          'Enter an author label',
                          'Введи имя автора',
                        )
                      : null,
                ),
              ],
              const SizedBox(height: 8),
              FamiliarOutlinedButton(
                key: const Key('skillFixtureImport'),
                onPressed: () async {
                  if (_instruction.text.trim().isNotEmpty) {
                    final replace = await showDialog<bool>(
                      context: context,
                      builder: (dialog) => FamiliarDialog(
                        title: Text(
                          devText(
                            context,
                            'Replace editor text with fixture?',
                            'Заменить текст редактора примером?',
                          ),
                        ),
                        content: Text(
                          devText(
                            context,
                            'Unsaved text in this editor will be replaced; saved versions remain unchanged.',
                            'Несохранённый текст в редакторе заменится; сохранённые версии не изменятся.',
                          ),
                        ),
                        actions: [
                          FamiliarTextButton(
                            onPressed: () => Navigator.pop(dialog, false),
                            child: Text(devText(context, 'Cancel', 'Отмена')),
                          ),
                          FamiliarFilledButton(
                            onPressed: () => Navigator.pop(dialog, true),
                            child: Text(
                              devText(context, 'Replace', 'Заменить'),
                            ),
                          ),
                        ],
                      ),
                    );
                    if (!mounted || replace != true) return;
                  }
                  if (!context.mounted) return;
                  _instruction.text = DemoDevelopmentRepository.fixtureText(
                    russian:
                        Localizations.localeOf(context).languageCode == 'ru',
                  );
                  if (_title.text.trim().isEmpty) {
                    _title.text = devText(
                      context,
                      'Imported example',
                      'Импортированный пример',
                    );
                  }
                },
                child: Text(
                  devText(
                    context,
                    'Load local fixture text',
                    'Загрузить текст локального примера',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              FamiliarFormField(
                key: const Key('skillInstruction'),
                controller: _instruction,
                maxLength: 16000,
                minLines: 8,
                maxLines: 14,
                style: const TextStyle(fontFamily: 'monospace'),
                decoration: InputDecoration(
                  labelText: devText(
                    context,
                    'Instruction (Markdown / YAML / code text)',
                    'Инструкция (Markdown / YAML / текст кода)',
                  ),
                  helperText: devText(
                    context,
                    'Lightweight syntax colors; text is never executed.',
                    'Лёгкая подсветка синтаксиса; текст не выполняется.',
                  ),
                  helperMaxLines: 2,
                  alignLabelWithHint: true,
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? devText(
                        context,
                        'Enter instruction text',
                        'Введи текст инструкции',
                      )
                    : null,
              ),
              const SizedBox(height: 8),
              FamiliarFormField(
                key: const Key('skillVersionNote'),
                controller: _note,
                maxLength: 400,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: devText(
                    context,
                    'Version note',
                    'Комментарий к версии',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FamiliarFilledButton(
                key: const Key('skillSave'),
                onPressed: _save,
                child: Text(
                  devText(
                    context,
                    'Save draft locally',
                    'Сохранить черновик локально',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
