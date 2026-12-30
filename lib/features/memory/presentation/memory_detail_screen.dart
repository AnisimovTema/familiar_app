import 'package:familiar/shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_fields.dart';
import '../../../shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../domain/memory.dart';
import 'memory_bloc.dart';
import 'memory_labels.dart';
import 'memory_navigation.dart';

void openMemoryDetail(BuildContext context, String id) {
  context.read<MemoryBloc>().add(MemoryDetailRequested(id));
  pushMemoryRoute(context, MemoryDetailScreen(id: id));
}

class MemoryRecordMetadata extends StatelessWidget {
  const MemoryRecordMetadata({required this.record, super.key});
  final MemoryRecord record;
  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(memoryOrigin(context, record.origin), style: style),
            Text(memoryReview(context, record.review), style: style),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '${memoryGroup(context, record.group)} · ${memoryDate(context, record.addedAt)}',
          style: style,
        ),
        Text(memorySource(context, record.source), style: style),
        if (record.originalConfidence != null)
          Text(
            memoryText(
              context,
              'Original demo inference score: ${(record.originalConfidence! * 100).round()}%',
              'Исходная демо-уверенность вывода: ${(record.originalConfidence! * 100).round()}%',
            ),
            style: style,
          ),
        if (record.tags.isNotEmpty) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final tag in record.tags)
                Text(
                  '#$tag',
                  style: style?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class MemoryFailureNotice extends StatelessWidget {
  const MemoryFailureNotice({super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      memoryText(
        context,
        'Local demo change could not be completed.',
        'Локальное демо-изменение не выполнено.',
      ),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

class MemoryDetailScreen extends StatelessWidget {
  const MemoryDetailScreen({required this.id, super.key});
  final String id;

  Future<void> _forget(BuildContext context) async {
    final bloc = context.read<MemoryBloc>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => FamiliarDialog(
        title: Text(
          memoryText(
            context,
            'Forget this demo fact?',
            'Забыть этот демо-факт?',
          ),
        ),
        content: Text(
          memoryText(
            context,
            'Only local fixture data and its links will be removed. Real memory is unchanged.',
            'Удалятся только локальная демо-запись и её связи. Реальная память не изменится.',
          ),
        ),
        actions: [
          FamiliarTextButton(
            key: const Key('memoryForgetCancel'),
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(memoryText(context, 'Cancel', 'Отмена')),
          ),
          FamiliarFilledButton(
            key: const Key('memoryForgetConfirm'),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(
              memoryText(context, 'Forget locally', 'Забыть локально'),
            ),
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true) return;
    bloc.add(MemoryForgotten(id, confirmed: true));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<MemoryBloc, MemoryState>(
    builder: (context, state) {
      final detail = state.details[id];
      if (detail == null) {
        return GlassFeaturePage(
          title: memoryText(context, 'Memory fact', 'Факт памяти'),
          children: [
            if (state.failed) const MemoryFailureNotice(),
            Text(memoryText(context, 'Fact unavailable', 'Факт недоступен')),
          ],
        );
      }
      final record = detail.record;
      return GlassFeaturePage(
        title: memoryText(context, 'Memory fact', 'Факт памяти'),
        trailing: FamiliarIconButton(
          key: const Key('memoryCorrect'),
          icon: const FamiliarIcon(FamiliarGlyph.editOutlined),
          tooltip: memoryText(
            context,
            'Correct local fact',
            'Исправить локальный факт',
          ),
          onPressed: () =>
              pushMemoryRoute(context, MemoryCorrectionScreen(record: record)),
        ),
        children: [
          Text(
            memoryDemo(context),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          if (state.failed) const MemoryFailureNotice(),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  record.fact,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                MemoryRecordMetadata(record: record),
                if (record.correctedAt != null)
                  Text(
                    '${memoryText(context, 'Corrected', 'Исправлено')}: ${memoryDate(context, record.correctedAt!)}',
                  ),
                const SizedBox(height: 8),
                Text(
                  memoryText(
                    context,
                    'Origin records how the fact arrived. Review is a separate local decision.',
                    'Источник показывает, как появился факт. Проверка — отдельное локальное решение.',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (record.review == MemoryReview.unreviewed)
                      FamiliarOutlinedButton(
                        key: const Key('memoryReviewConfirm'),
                        onPressed: () =>
                            context.read<MemoryBloc>().add(MemoryConfirmed(id)),
                        child: Text(
                          memoryText(
                            context,
                            'Confirm locally',
                            'Подтвердить локально',
                          ),
                        ),
                      ),
                    FamiliarOutlinedButton(
                      key: const Key('memoryForget'),
                      onPressed: () => _forget(context),
                      child: Text(
                        memoryText(
                          context,
                          'Forget locally',
                          'Забыть локально',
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
                  memoryText(context, 'Explicit relationships', 'Явные связи'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (detail.related.isEmpty)
                  Text(
                    memoryText(
                      context,
                      'No explicit links',
                      'Нет явных связей',
                    ),
                  ),
                for (final related in detail.related)
                  FamiliarTile(
                    contentPadding: EdgeInsets.zero,
                    key: Key('memoryRelated:${related.record.id}'),
                    title: Text(related.record.fact),
                    subtitle: Text(memoryRelation(context, related.relation)),
                    trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                    onTap: () => openMemoryDetail(context, related.record.id),
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

class MemoryCorrectionScreen extends StatefulWidget {
  const MemoryCorrectionScreen({required this.record, super.key});
  final MemoryRecord record;
  @override
  State<MemoryCorrectionScreen> createState() => _MemoryCorrectionScreenState();
}

class _MemoryCorrectionScreenState extends State<MemoryCorrectionScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _fact, _tags;
  @override
  void initState() {
    super.initState();
    _fact = TextEditingController(text: widget.record.fact);
    _tags = TextEditingController(text: widget.record.tags.join(', '));
  }

  @override
  void dispose() {
    _fact.dispose();
    _tags.dispose();
    super.dispose();
  }

  List<String> _tagList() => _tags.text
      .split(',')
      .map((tag) => tag.trim())
      .where((tag) => tag.isNotEmpty)
      .toList();
  void _save() {
    final correction = MemoryCorrection(_fact.text, _tagList());
    if (!_form.currentState!.validate() || !correction.valid) return;
    context.read<MemoryBloc>().add(
      MemoryCorrected(widget.record.id, correction),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => GlassFeaturePage(
    title: memoryText(context, 'Correct demo fact', 'Исправить демо-факт'),
    children: [
      Text(memoryDemo(context)),
      const SizedBox(height: 8),
      GlassPanel(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                memoryText(
                  context,
                  'Origin, source, added date and original inference score remain unchanged.',
                  'Тип памяти, источник, дата добавления и исходная уверенность вывода не изменятся.',
                ),
              ),
              const SizedBox(height: 8),
              FamiliarFormField(
                key: const Key('memoryFactInput'),
                controller: _fact,
                maxLength: 240,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: memoryText(context, 'Fact', 'Факт'),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? memoryText(context, 'Enter a fact', 'Введи факт')
                    : null,
              ),
              const SizedBox(height: 8),
              FamiliarFormField(
                key: const Key('memoryTagsInput'),
                controller: _tags,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: memoryText(
                    context,
                    'Tags separated by commas',
                    'Теги через запятую',
                  ),
                ),
                validator: (_) {
                  final tags = _tagList();
                  if (tags.length > 8 ||
                      tags.any((tag) => tag.length > 32) ||
                      tags.map((tag) => tag.toLowerCase()).toSet().length !=
                          tags.length) {
                    return memoryText(
                      context,
                      'Use up to eight unique short tags',
                      'До восьми уникальных коротких тегов',
                    );
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              FamiliarFilledButton(
                key: const Key('memoryCorrectionSave'),
                onPressed: _save,
                child: Text(
                  memoryText(
                    context,
                    'Save correction locally',
                    'Сохранить исправление локально',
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
