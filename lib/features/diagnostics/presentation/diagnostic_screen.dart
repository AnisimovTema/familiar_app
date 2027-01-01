import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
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

enum _CopyStatus { none, copied, failed }

class _DiagnosticScreenState extends State<DiagnosticScreen> {
  String? _preview;
  int? _reviewRevision;
  int _operation = 0;
  bool _busy = false;
  bool _failed = false;
  _CopyStatus _copyStatus = _CopyStatus.none;
  static const _share = MethodChannel(
    'tech.restoreinternet.familiar/diagnostic_share_v1',
  );
  @override
  void initState() {
    super.initState();
    widget.log.addListener(_scopeChanged);
    _refresh();
  }

  @override
  void didUpdateWidget(covariant DiagnosticScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.log, widget.log)) {
      oldWidget.log.removeListener(_scopeChanged);
      widget.log.addListener(_scopeChanged);
      _invalidateReview();
    }
  }

  @override
  void dispose() {
    widget.log.removeListener(_scopeChanged);
    _invalidateReview();
    super.dispose();
  }

  void _invalidateReview() {
    _operation++;
    _preview = null;
    _reviewRevision = null;
    _busy = false;
    _failed = false;
    _copyStatus = _CopyStatus.none;
  }

  void _scopeChanged() {
    if (!mounted) return;
    // Provider replacement can retire this log during another route's build.
    // Drop reviewed bytes and invalidate pending taps synchronously; repaint
    // after that frame if Flutter cannot mark this unrelated route now.
    _invalidateReview();
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  void _refresh() {
    _invalidateReview();
    if (widget.log.available) {
      _preview = widget.log.snapshot();
      _reviewRevision = widget.log.reviewRevision;
    }
  }

  bool get _reviewValid =>
      _preview != null &&
      _reviewRevision != null &&
      widget.log.canReview(_reviewRevision!);
  bool _stillCurrent(int operation) =>
      mounted && operation == _operation && _reviewValid;
  Future<void> _export(int reviewedOperation) async {
    if (_busy || !_reviewValid || reviewedOperation != _operation) return;
    final reviewed = _preview!;
    final operation = ++_operation;
    setState(() {
      _busy = true;
      _failed = false;
      _copyStatus = _CopyStatus.none;
    });
    try {
      // Explicit dispatch, exact reviewed bytes. A native request already
      // accepted by OS cannot be recalled by this Dart view on lock/signout.
      if (!_stillCurrent(operation)) return;
      final result = await _share.invokeMethod<bool>(
        'share',
        Uint8List.fromList(utf8.encode(reviewed)),
      );
      if (result != true && _stillCurrent(operation)) {
        setState(() => _failed = true);
      }
    } catch (_) {
      if (_stillCurrent(operation)) setState(() => _failed = true);
    } finally {
      if (_stillCurrent(operation)) setState(() => _busy = false);
    }
  }

  Future<void> _copy(int reviewedOperation) async {
    if (_busy || !_reviewValid || reviewedOperation != _operation) return;
    final reviewed = _preview!;
    final operation = ++_operation;
    setState(() {
      _busy = true;
      _copyStatus = _CopyStatus.none;
      _failed = false;
    });
    try {
      // Only a separate, explicit user tap can copy. Never fall back to
      // clipboard automatically after a rejected/unsupported share.
      if (!_stillCurrent(operation)) return;
      await Clipboard.setData(ClipboardData(text: reviewed));
      if (_stillCurrent(operation)) {
        setState(() => _copyStatus = _CopyStatus.copied);
      }
    } catch (_) {
      if (_stillCurrent(operation)) {
        setState(() => _copyStatus = _CopyStatus.failed);
      }
    } finally {
      if (_stillCurrent(operation)) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final available = widget.log.available;
    final reviewed = _reviewValid;
    final reviewedOperation = _operation;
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
            if (!available)
              Text(
                ru
                    ? 'Журнал недоступен: сессия заблокирована или изменена.'
                    : 'Log unavailable: session locked or changed.',
                key: const Key('diagnosticsUnavailable'),
              ),
            if (available) ...[
              Text(
                ru
                    ? 'Локальный журнал этой сессии. Без текста чатов, учётных данных, сетевых запросов и идентификаторов. Проверьте содержимое ниже перед отправкой. Ничего не отправляется автоматически.'
                    : 'Local log for this session. No chat text, credentials, network requests or identifiers. Review the content below before sharing. Nothing is sent automatically.',
              ),
              const SizedBox(height: 12),
              FamiliarButton(
                key: const Key('diagnosticsRefresh'),
                kind: FamiliarButtonKind.tonal,
                onPressed: _busy ? null : () => setState(_refresh),
                child: Text(ru ? 'Обновить отчёт' : 'Refresh report'),
              ),
              FamiliarButton(
                key: const Key('diagnosticsClear'),
                kind: FamiliarButtonKind.outline,
                onPressed: _busy
                    ? null
                    : () {
                        widget.log.clear();
                        setState(_refresh);
                      },
                child: Text(ru ? 'Очистить журнал' : 'Clear log'),
              ),
              FamiliarButton(
                key: const Key('diagnosticsShare'),
                kind: FamiliarButtonKind.primary,
                onPressed: _busy || !reviewed
                    ? null
                    : () => _export(reviewedOperation),
                child: Text(ru ? 'Поделиться отчётом…' : 'Share report…'),
              ),
              if (_failed)
                Text(
                  ru
                      ? 'Не удалось подтвердить открытие меню отправки. Если оно не появилось, можно скопировать отчёт вручную.'
                      : 'Could not confirm the share sheet opened. If it did not appear, you can copy the report manually.',
                ),
              const SizedBox(height: 8),
              Text(
                ru
                    ? 'Буфер обмена управляется устройством: его история или синхронизация могут сохранять копии. Вставьте отчёт в нужный чат самостоятельно.'
                    : 'The device controls the clipboard: history or sync may retain copies. Paste the report into your chosen chat yourself.',
                style: FamiliarEditorialType.secondary(context),
              ),
              FamiliarButton(
                key: const Key('diagnosticsCopy'),
                kind: FamiliarButtonKind.outline,
                onPressed: _busy || !reviewed
                    ? null
                    : () => _copy(reviewedOperation),
                child: Text(
                  ru ? 'Скопировать проверенный отчёт' : 'Copy reviewed report',
                ),
              ),
              if (_copyStatus == _CopyStatus.copied)
                Text(
                  ru
                      ? 'Отчёт скопирован. Familiar не отправлял его.'
                      : 'Report copied. Familiar did not send it.',
                ),
              if (_copyStatus == _CopyStatus.failed)
                Text(
                  ru
                      ? 'Не удалось скопировать. Можно выделить текст отчёта вручную.'
                      : 'Could not copy. You can select the report text manually.',
                ),
              const SizedBox(height: 12),
              if (reviewed)
                FamiliarEditorialSurface(
                  child: SelectableText(
                    _preview!,
                    key: const Key('diagnosticsPreview'),
                  ),
                )
              else
                Text(
                  ru
                      ? 'Обновите отчёт для повторной проверки.'
                      : 'Refresh the report to review it again.',
                  key: const Key('diagnosticsReviewExpired'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
