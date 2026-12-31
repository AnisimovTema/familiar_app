import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_editorial.dart';
import '../../../shared/presentation/familiar_progress.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../domain/demo_transfer.dart';
import 'files_navigation.dart';

class FileExchangeScreen extends StatelessWidget {
  const FileExchangeScreen({
    required this.scopeLabel,
    required this.allowDemo,
    super.key,
  });
  final String scopeLabel;
  final bool allowDemo;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => DemoTransferCubit(),
    child: BlocBuilder<DemoTransferCubit, DemoTransferState>(
      builder: (context, state) {
        final bloc = context.read<DemoTransferCubit>();
        final active =
            state.phase == DemoTransferPhase.running ||
            state.phase == DemoTransferPhase.paused;
        final status = switch (state.phase) {
          DemoTransferPhase.idle => fileText(
            context,
            'Ready for fixture preview',
            'Готово к демо-проверке',
          ),
          DemoTransferPhase.running => fileText(
            context,
            'Verifying fixture chunks',
            'Проверяются демо-блоки',
          ),
          DemoTransferPhase.paused => fileText(context, 'Paused', 'Пауза'),
          DemoTransferPhase.complete => fileText(
            context,
            'Fixture checksum verified',
            'Контрольная сумма демо проверена',
          ),
          DemoTransferPhase.cancelled => fileText(
            context,
            'Cancelled; memory discarded',
            'Отменено; память очищена',
          ),
          DemoTransferPhase.failed => fileText(
            context,
            'Verification failed; memory discarded',
            'Проверка не прошла; память очищена',
          ),
        };
        return GlassFeaturePage(
          title: fileText(context, 'File exchange', 'Обмен файлами'),
          editorialHeader: true,
          maxContentWidth: 640,
          children: [
            Text(scopeLabel, style: FamiliarEditorialType.secondary(context)),
            const SizedBox(height: 8),
            FamiliarEditorialSurface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fileText(context, 'Not connected', 'Нет подключения'),
                    key: const Key('exchangeUnavailable'),
                    style: FamiliarEditorialType.section(context),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    fileText(
                      context,
                      'Actual upload, download and file picker are unavailable. No files are read or saved on your device.',
                      'Настоящая загрузка, скачивание и выбор файлов недоступны. На устройстве ничего не читается и не сохраняется.',
                    ),
                  ),
                ],
              ),
            ),
            if (allowDemo) ...[
              const SizedBox(height: 20),
              Text(
                fileText(context, 'In-memory demo', 'Демо в памяти'),
                style: FamiliarEditorialType.section(context),
              ),
              const SizedBox(height: 6),
              Text(
                fileText(
                  context,
                  'The preview verifies chunks of a synthetic 64 KiB fixture, not a selected file or a scope grant. Pause and resume work only while this screen is open.',
                  'Предпросмотр проверяет блоки синтетического примера 64 КиБ, не выбранный файл или разрешение области. Пауза и продолжение работают только на этом экране.',
                ),
                style: FamiliarEditorialType.secondary(context),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FamiliarOutlinedButton(
                    key: const Key('exchangeUploadDemo'),
                    onPressed: active
                        ? null
                        : () => bloc.start(DemoTransferDirection.upload),
                    child: Text(
                      fileText(context, 'Upload demo', 'Демо загрузки'),
                    ),
                  ),
                  FamiliarOutlinedButton(
                    key: const Key('exchangeDownloadDemo'),
                    onPressed: active
                        ? null
                        : () => bloc.start(DemoTransferDirection.download),
                    child: Text(
                      fileText(context, 'Download demo', 'Демо скачивания'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FamiliarEditorialSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (state.direction != null)
                      Text(
                        state.direction == DemoTransferDirection.upload
                            ? fileText(
                                context,
                                'Upload fixture',
                                'Демо загрузки',
                              )
                            : fileText(
                                context,
                                'Download fixture',
                                'Демо скачивания',
                              ),
                        style: FamiliarEditorialType.meta(context),
                      ),
                    Text(
                      status,
                      key: const Key('exchangeStatus'),
                      style: FamiliarEditorialType.section(context),
                    ),
                    const SizedBox(height: 8),
                    if (state.totalBytes > 0) ...[
                      Text(
                        fileText(
                          context,
                          '${state.verifiedBytes} / ${state.totalBytes} verified bytes in memory',
                          '${state.verifiedBytes} / ${state.totalBytes} проверено байт в памяти',
                        ),
                        key: const Key('exchangeBytes'),
                      ),
                      const SizedBox(height: 8),
                      FamiliarLinearProgress(
                        key: const Key('exchangeProgress'),
                        value: state.progress,
                        semanticsLabel: fileText(
                          context,
                          'Fixture verification',
                          'Проверка демо',
                        ),
                        semanticsValue: '${(state.progress * 100).round()}%',
                      ),
                    ],
                    if (state.phase == DemoTransferPhase.complete)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          fileText(
                            context,
                            'No real transfer or saved file. Fixture bytes discarded.',
                            'Реальной передачи или сохранённого файла нет. Демо-байты очищены.',
                          ),
                        ),
                      ),
                    if (active) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (state.phase == DemoTransferPhase.running)
                            FamiliarTextButton(
                              key: const Key('exchangePause'),
                              onPressed: bloc.pause,
                              child: Text(fileText(context, 'Pause', 'Пауза')),
                            )
                          else
                            FamiliarFilledButton(
                              key: const Key('exchangeResume'),
                              onPressed: bloc.resume,
                              child: Text(
                                fileText(context, 'Resume', 'Продолжить'),
                              ),
                            ),
                          FamiliarTextButton(
                            key: const Key('exchangeCancel'),
                            onPressed: bloc.cancel,
                            child: Text(
                              fileText(context, 'Cancel', 'Отменить'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}
