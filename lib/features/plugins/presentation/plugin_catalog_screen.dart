import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_editorial.dart';
import '../../../shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_progress.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../../auth/presentation/auth_bloc.dart';
import '../data/demo_plugin_catalog_repository.dart';
import '../domain/plugin_catalog.dart';
import '../domain/plugin_revision_diff.dart';
import 'plugin_revision_diff_screen.dart';
import 'plugin_catalog_bloc.dart';

String pluginText(BuildContext context, String en, String ru) =>
    Localizations.localeOf(context).languageCode == 'ru' ? ru : en;
String pluginHeading(BuildContext context) =>
    pluginText(context, 'Plugins', 'Плагины');
String _status(BuildContext c, PluginDraftStatus status) => switch (status) {
  PluginDraftStatus.draft => pluginText(c, 'Draft', 'Черновик'),
  PluginDraftStatus.reviewRequested => pluginText(
    c,
    'Review requested',
    'Запрошена проверка',
  ),
};
String _submitter(BuildContext c, PluginSubmitter submitter) =>
    switch (submitter) {
      PluginSubmitter.ownerLocal => pluginText(
        c,
        'Owner (local fixture)',
        'Владелец (локальный пример)',
      ),
      PluginSubmitter.assistessaDraft => pluginText(
        c,
        'Assistessa (draft fixture)',
        'Ассистесса (пример черновика)',
      ),
    };

void openPluginCatalog(BuildContext context) {
  final auth = context.read<AuthBloc>();
  if (auth.state.stage != AuthStage.unlocked || auth.state.session == null) {
    return;
  }
  final demo = auth.state.session!.isDemo;
  _pushProtected(
    context,
    BlocProvider(
      create: (_) => PluginCatalogBloc(
        demo
            ? DemoPluginCatalogRepository()
            : const UnavailablePluginCatalogRepository(),
      )..add(const PluginCatalogOpened()),
      child: PluginCatalogScreen(demo: demo),
    ),
  );
}

/// The exact app session owns each route. No route survives lock, sign-out or a
/// replacement session. AuthGate also pops every app-owned detail route.
void _pushProtected(BuildContext context, Widget screen) {
  final auth = context.read<AuthBloc>();
  final id = auth.state.session?.id;
  if (id == null || auth.state.stage != AuthStage.unlocked) return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: auth,
        child: BlocBuilder<AuthBloc, AuthState>(
          builder: (_, state) =>
              state.stage == AuthStage.unlocked && state.session?.id == id
              ? screen
              : const SizedBox.shrink(),
        ),
      ),
    ),
  );
}

class PluginCatalogScreen extends StatelessWidget {
  const PluginCatalogScreen({required this.demo, super.key});
  final bool demo;
  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<PluginCatalogBloc, PluginCatalogState>(
    builder: (context, state) {
      final bloc = context.read<PluginCatalogBloc>();
      return GlassFeaturePage(
        title: pluginHeading(context),
        editorialHeader: true,
        maxContentWidth: 640,
        children: [
          _PluginNotice(demo: demo),
          if (demo) ...[
            const SizedBox(height: 24),
            FamiliarSectionHeading(
              pluginText(context, 'Draft versions', 'Версии черновиков'),
              trailing: state.loaded && state.failure == null
                  ? Text(
                      '${state.items.length}',
                      style: FamiliarEditorialType.meta(context),
                    )
                  : null,
            ),
            const SizedBox(height: 8),
            if (state.loading && !state.loaded) const FamiliarLinearProgress(),
            if (state.failure != null)
              _PluginFailure(
                failure: state.failure!,
                onRetry: demo
                    ? () => bloc.add(const PluginCatalogOpened())
                    : null,
              ),
            if (state.loaded && state.failure == null && state.items.isEmpty)
              Text(
                pluginText(
                  context,
                  'No draft versions.',
                  'Нет версий черновиков.',
                ),
                style: FamiliarEditorialType.secondary(context),
              ),
            if (state.items.isNotEmpty)
              FamiliarEditorialSurface(
                radius: 24,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < state.items.length; i++) ...[
                      if (i > 0) const FamiliarEditorialDivider(),
                      _PluginSummaryRow(
                        summary: state.items[i],
                        onOpen: () => _pushProtected(
                          context,
                          BlocProvider(
                            create: (_) => PluginDetailBloc(
                              bloc.repository,
                              state.items[i],
                            )..add(const PluginDetailRequested()),
                            child: PluginDetailScreen(
                              expected: state.items[i],
                              previousVersions:
                                  state.items
                                      .where(
                                        (candidate) =>
                                            candidate.ref.pluginId ==
                                                state.items[i].ref.pluginId &&
                                            comparePluginVersions(
                                                  candidate.ref,
                                                  state.items[i].ref,
                                                ) <
                                                0,
                                      )
                                      .toList()
                                    ..sort(
                                      (a, b) =>
                                          comparePluginVersions(b.ref, a.ref),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (state.loading && state.loaded)
              const Padding(
                padding: EdgeInsets.all(8),
                child: FamiliarLinearProgress(),
              ),
            if (state.nextAfter != null &&
                !state.loading &&
                state.failure == null)
              FamiliarTextButton(
                key: const Key('pluginCatalogMore'),
                onPressed: () => bloc.add(const PluginCatalogMoreRequested()),
                child: Text(
                  pluginText(context, 'Show more', 'Показать больше'),
                ),
              ),
          ],
        ],
      );
    },
  );
}

class _PluginNotice extends StatelessWidget {
  const _PluginNotice({required this.demo});
  final bool demo;
  @override
  Widget build(BuildContext context) => FamiliarEditorialSurface(
    radius: 24,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            FamiliarIcon(
              FamiliarGlyph.lockOutline,
              color: FamiliarEditorialTheme.of(context).accent,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                demo
                    ? pluginText(
                        context,
                        'Offline catalog demo',
                        'Демо-каталог без подключения',
                      )
                    : pluginText(
                        context,
                        'Catalog unavailable',
                        'Каталог недоступен',
                      ),
                style: FamiliarEditorialType.section(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          demo
              ? pluginText(
                  context,
                  'Read-only local examples. Drafts are not installed or executable. A review request is not approval.',
                  'Локальные примеры, только чтение. Черновики не исполняются. Запрос проверки не означает одобрение.',
                )
              : pluginText(
                  context,
                  'Core has no mobile catalog permission or API. No plugin content was requested.',
                  'У ядра нет мобильного API и разрешения на каталог. Содержимое плагинов не запрашивалось.',
                ),
          style: FamiliarEditorialType.secondary(context),
        ),
      ],
    ),
  );
}

class _PluginSummaryRow extends StatelessWidget {
  const _PluginSummaryRow({required this.summary, required this.onOpen});
  final PluginSummary summary;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) => FamiliarTile(
    key: Key('pluginVersion:${summary.ref.key}'),
    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
    title: Text(summary.name, style: FamiliarEditorialType.item(context)),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${summary.ref.label} · ${_status(context, summary.status)}',
          style: FamiliarEditorialType.secondary(context),
        ),
        Text(
          _submitter(context, summary.submitter),
          style: FamiliarEditorialType.meta(context),
        ),
      ],
    ),
    trailing: const FamiliarIcon(FamiliarGlyph.chevronRight, size: 18),
    onTap: onOpen,
  );
}

class _PluginFailure extends StatelessWidget {
  const _PluginFailure({required this.failure, this.onRetry});
  final PluginCatalogFailureKind failure;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(switch (failure) {
        PluginCatalogFailureKind.unavailable => pluginText(
          context,
          'Catalog is unavailable.',
          'Каталог недоступен.',
        ),
        PluginCatalogFailureKind.missing => pluginText(
          context,
          'This exact version is unavailable.',
          'Эта версия недоступна.',
        ),
        PluginCatalogFailureKind.malformed ||
        PluginCatalogFailureKind.mismatch => pluginText(
          context,
          'Version or content could not be verified. No draft is displayed.',
          'Не удалось проверить версию или содержимое. Черновик не отображается.',
        ),
      }, style: FamiliarEditorialType.body(context)),
      if (onRetry != null)
        FamiliarTextButton(
          onPressed: onRetry,
          child: Text(pluginText(context, 'Retry', 'Повторить')),
        ),
    ],
  );
}

class PluginDetailScreen extends StatelessWidget {
  const PluginDetailScreen({
    required this.expected,
    this.previousVersions = const [],
    super.key,
  });
  final PluginSummary expected;
  final List<PluginSummary> previousVersions;
  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<PluginDetailBloc, PluginDetailState>(
    builder: (context, state) {
      final detail = state.detail;
      return GlassFeaturePage(
        title: pluginText(context, 'Plugin version', 'Версия плагина'),
        editorialHeader: true,
        maxContentWidth: 640,
        children: [
          if (state.loading) const FamiliarLinearProgress(),
          if (state.failure != null)
            _PluginFailure(
              failure: state.failure!,
              onRetry: () => context.read<PluginDetailBloc>().add(
                const PluginDetailRequested(),
              ),
            ),
          if (detail != null) ...[
            _PluginIdentity(detail: detail),
            if (previousVersions.isNotEmpty) ...[
              const SizedBox(height: 12),
              FamiliarTextButton(
                key: const Key('pluginCompareOpen'),
                onPressed: () {
                  final repository = context
                      .read<PluginDetailBloc>()
                      .repository;
                  if (repository is! DemoPluginCatalogRepository) return;
                  void open(PluginSummary previous, BuildContext c) =>
                      _pushProtected(
                        c,
                        PluginRevisionDiffScreen(
                          repository: repository,
                          before: previous,
                          after: expected,
                        ),
                      );
                  if (previousVersions.length == 1) {
                    open(previousVersions.single, context);
                  } else {
                    _pushProtected(
                      context,
                      GlassFeaturePage(
                        title: pluginText(
                          context,
                          'Choose earlier version',
                          'Выберите предыдущую версию',
                        ),
                        editorialHeader: true,
                        maxContentWidth: 640,
                        children: [
                          Text(
                            pluginText(
                              context,
                              'Compare with one of the loaded versions.',
                              'Сравнение с одной из загруженных версий.',
                            ),
                          ),
                          for (final previous in previousVersions)
                            Builder(
                              builder: (c) => FamiliarTile(
                                key: Key('pluginCompare:${previous.ref.key}'),
                                title: Text(previous.ref.label),
                                subtitle: Text(previous.authorClaim),
                                onTap: () => open(previous, c),
                              ),
                            ),
                        ],
                      ),
                    );
                  }
                },
                child: Text(
                  previousVersions.length == 1
                      ? '${pluginText(context, "Compare with", "Сравнить с")} ${previousVersions.single.ref.label}'
                      : pluginText(
                          context,
                          'Compare with earlier version',
                          'Сравнить с предыдущей версией',
                        ),
                ),
              ),
            ],
            const SizedBox(height: 24),
            FamiliarSectionHeading(
              pluginText(
                context,
                'Provenance and version',
                'Происхождение и версия',
              ),
            ),
            const SizedBox(height: 8),
            _PluginFact(
              label: pluginText(
                context,
                'Declared author (unverified)',
                'Заявленный автор (не проверен)',
              ),
              value: detail.summary.authorClaim,
            ),
            _PluginFact(
              label: pluginText(
                context,
                'Submitted by (fixture)',
                'Кто предложил (пример)',
              ),
              value: _submitter(context, detail.summary.submitter),
            ),
            _PluginFact(
              label: pluginText(
                context,
                'Provenance claim',
                'Заявленное происхождение',
              ),
              value: detail.provenanceClaim,
            ),
            _PluginFact(
              label: pluginText(context, 'Created (UTC)', 'Создано (UTC)'),
              value: _utcLabel(context, detail.summary.createdAt),
            ),
            if (detail.summary.reviewRequestedAt != null)
              _PluginFact(
                label: pluginText(
                  context,
                  'Review requested (UTC)',
                  'Запрос проверки (UTC)',
                ),
                value: _utcLabel(context, detail.summary.reviewRequestedAt!),
              ),
            _PluginFact(
              label: pluginText(context, 'Changes', 'Изменения'),
              value: detail.changelog,
            ),
            _PluginFact(
              label: pluginText(
                context,
                'Content SHA-256 (not a signature)',
                'SHA-256 содержимого (не подпись)',
              ),
              value: detail.summary.contentDigest,
            ),
            const SizedBox(height: 24),
            FamiliarSectionHeading(
              pluginText(
                context,
                'Declared capabilities',
                'Заявленные возможности',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              pluginText(
                context,
                'These are declarations, not granted permissions or registered tools.',
                'Это декларации, а не разрешения или зарегистрированные инструменты.',
              ),
              style: FamiliarEditorialType.secondary(context),
            ),
            for (final action in detail.actions) ...[
              const SizedBox(height: 8),
              _PluginActionView(action: action),
            ],
            const SizedBox(height: 24),
            FamiliarSectionHeading(
              pluginText(
                context,
                'Inert draft files',
                'Файлы черновика (текст)',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              pluginText(
                context,
                'Read-only text. No import, file access or execution.',
                'Только просмотр текста. Нет импорта, доступа к диску и исполнения.',
              ),
              style: FamiliarEditorialType.secondary(context),
            ),
            const SizedBox(height: 8),
            for (final name in [
              'instructions.md',
              ...detail.files.keys.where((v) => v != 'instructions.md'),
            ])
              FamiliarTile(
                key: Key('pluginFile:$name'),
                leading: const FamiliarIcon(FamiliarGlyph.descriptionOutlined),
                title: Text(name),
                trailing: const FamiliarIcon(
                  FamiliarGlyph.chevronRight,
                  size: 18,
                ),
                onTap: () => _pushProtected(
                  context,
                  PluginFilePreview(name: name, content: detail.files[name]!),
                ),
              ),
          ],
        ],
      );
    },
  );
}

class _PluginIdentity extends StatelessWidget {
  const _PluginIdentity({required this.detail});
  final PluginDetail detail;
  @override
  Widget build(BuildContext context) => FamiliarEditorialSurface(
    radius: 24,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(detail.summary.name, style: FamiliarEditorialType.page(context)),
        const SizedBox(height: 4),
        Text(
          '${detail.summary.ref.pluginId} · ${detail.summary.ref.label}',
          style: FamiliarEditorialType.meta(context),
        ),
        const SizedBox(height: 12),
        Text(
          _status(context, detail.summary.status),
          style: FamiliarEditorialType.section(context),
        ),
        const SizedBox(height: 4),
        Text(
          pluginText(
            context,
            'Demo only · not approved · not executable',
            'Только демо · не одобрено · не исполняется',
          ),
          style: FamiliarEditorialType.secondary(context),
        ),
      ],
    ),
  );
}

String _utcLabel(BuildContext context, DateTime utc) {
  final localizations = MaterialLocalizations.of(context);
  return '${localizations.formatShortDate(utc)} · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(utc), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}';
}

class _PluginFact extends StatelessWidget {
  const _PluginFact({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: FamiliarEditorialType.meta(context)),
        const SizedBox(height: 3),
        SelectableText(value, style: FamiliarEditorialType.body(context)),
      ],
    ),
  );
}

class _PluginActionView extends StatelessWidget {
  const _PluginActionView({required this.action});
  final PluginAction action;
  @override
  Widget build(BuildContext context) => FamiliarEditorialSurface(
    radius: 20,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(action.name, style: FamiliarEditorialType.item(context)),
        SelectableText(
          action.capability,
          style: FamiliarEditorialType.secondary(context),
        ),
        const SizedBox(height: 8),
        Text(
          pluginText(context, 'Arguments', 'Аргументы'),
          style: FamiliarEditorialType.meta(context),
        ),
        if (action.arguments.isEmpty)
          Text(
            pluginText(context, 'None', 'Нет'),
            style: FamiliarEditorialType.body(context),
          ),
        for (final entry in action.arguments.entries)
          SelectableText(
            '${entry.key}: ${entry.value.type.name}${switch (entry.value.type) {
              PluginValueType.string => ' (maxLength: ${entry.value.maxLength})',
              PluginValueType.integer => ' (${entry.value.minimum}…${entry.value.maximum})',
              PluginValueType.boolean => '',
            }}',
            style: FamiliarEditorialType.body(context),
          ),
        const SizedBox(height: 8),
        Text(
          pluginText(context, 'Result declaration', 'Описание результата'),
          style: FamiliarEditorialType.meta(context),
        ),
        for (final entry in action.results.entries)
          SelectableText(
            '${entry.key}: ${entry.value.name}',
            style: FamiliarEditorialType.body(context),
          ),
      ],
    ),
  );
}

class PluginFilePreview extends StatelessWidget {
  const PluginFilePreview({
    required this.name,
    required this.content,
    super.key,
  });
  final String name, content;
  @override
  Widget build(BuildContext context) => GlassFeaturePage(
    title: pluginText(context, 'Draft text', 'Текст черновика'),
    editorialHeader: true,
    maxContentWidth: 640,
    children: [
      Text(name, style: FamiliarEditorialType.section(context)),
      const SizedBox(height: 8),
      Text(
        pluginText(
          context,
          'Synthetic, read-only. This text is never interpreted or executed.',
          'Синтетический текст, только чтение. Не интерпретируется и не исполняется.',
        ),
        style: FamiliarEditorialType.secondary(context),
      ),
      const SizedBox(height: 12),
      FamiliarEditorialSurface(
        child: SelectableText(
          content,
          key: const Key('pluginInertText'),
          style: FamiliarEditorialType.body(context),
        ),
      ),
    ],
  );
}
