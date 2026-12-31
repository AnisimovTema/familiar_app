import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_editorial.dart';
import '../domain/diagnostics.dart';

class DiagnosticScreen extends StatefulWidget {
  const DiagnosticScreen({required this.log, super.key});
  final Diagnostics log;
  @override
  State<DiagnosticScreen> createState() => _DiagnosticScreenState();
}

class _DiagnosticScreenState extends State<DiagnosticScreen> {
  late String _preview = widget.log.snapshot();
  bool _busy = false;
  bool _failed = false;
  static const _share = MethodChannel(
    'tech.restoreinternet.familiar/diagnostic_share_v1',
  );
  Future<void> _export() async {
    if (_busy) return;
    final reviewed = _preview;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final result = await _share.invokeMethod<bool>(
        'share',
        Uint8List.fromList(utf8.encode(reviewed)),
      );
      if (result != true && mounted) setState(() => _failed = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FamiliarButton(
              kind: FamiliarButtonKind.plain,
              onPressed: () => Navigator.of(context).pop(),
              child: Text(ru ? 'Назад' : 'Back'),
            ),
            Text(
              ru ? 'Диагностика' : 'Diagnostics',
              style: FamiliarEditorialType.page(context),
            ),
            const SizedBox(height: 8),
            Text(
              ru
                  ? 'Локальный журнал этой сессии. Без текста чатов, учётных данных, сетевых запросов и идентификаторов. Проверьте содержимое ниже перед отправкой. Ничего не отправляется автоматически.'
                  : 'Local log for this session. No chat text, credentials, network requests or identifiers. Review the content below before sharing. Nothing is sent automatically.',
            ),
            const SizedBox(height: 12),
            FamiliarButton(
              key: const Key('diagnosticsRefresh'),
              kind: FamiliarButtonKind.tonal,
              onPressed: _busy
                  ? null
                  : () => setState(() => _preview = widget.log.snapshot()),
              child: Text(ru ? 'Обновить отчёт' : 'Refresh report'),
            ),
            FamiliarButton(
              key: const Key('diagnosticsClear'),
              kind: FamiliarButtonKind.outline,
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      widget.log.clear();
                      _preview = widget.log.snapshot();
                    }),
              child: Text(ru ? 'Очистить журнал' : 'Clear log'),
            ),
            FamiliarButton(
              key: const Key('diagnosticsShare'),
              kind: FamiliarButtonKind.primary,
              onPressed: _busy ? null : _export,
              child: Text(ru ? 'Поделиться отчётом…' : 'Share report…'),
            ),
            if (_failed)
              Text(
                ru
                    ? 'Не удалось открыть экспорт на этом устройстве.'
                    : 'Export could not be opened on this device.',
              ),
            const SizedBox(height: 12),
            FamiliarEditorialSurface(
              child: SelectableText(
                _preview,
                key: const Key('diagnosticsPreview'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
