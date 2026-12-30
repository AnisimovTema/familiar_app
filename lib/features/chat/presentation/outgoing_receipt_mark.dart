import 'package:flutter/material.dart';

import '../../../shared/presentation/familiar_editorial.dart';
import '../../../shared/presentation/familiar_icon.dart';
import '../domain/outgoing_receipt.dart';

/// One check = explicit delivered receipt; two = explicit read receipt with
/// delivered prerequisite. No meaning is inferred from message generation.
class OutgoingReceiptMark extends StatelessWidget {
  const OutgoingReceiptMark({required this.status, super.key});
  final OutgoingStatus status;
  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final checks = status.checkCount;
    final kind =
        checks == 0 &&
            (status.kind == OutgoingStatusKind.delivered ||
                status.kind == OutgoingStatusKind.read)
        ? OutgoingStatusKind.unknown
        : status.kind;
    final baseLabel = switch (kind) {
      OutgoingStatusKind.sending => ru ? 'Отправка…' : 'Sending…',
      OutgoingStatusKind.accepted =>
        ru
            ? 'Принято · доставка не подтверждена'
            : 'Accepted · delivery unconfirmed',
      OutgoingStatusKind.unknown =>
        ru ? 'Доставка не подтверждена' : 'Delivery unconfirmed',
      OutgoingStatusKind.sendFailed =>
        ru
            ? 'Ошибка отправки · доставка не подтверждена'
            : 'Send failed · delivery unconfirmed',
      OutgoingStatusKind.delivered => ru ? 'Доставлено' : 'Delivered',
      OutgoingStatusKind.read => ru ? 'Прочитано' : 'Read',
    };
    final label = status.synthetic
        ? (ru ? 'Демо: $baseLabel' : 'Demo: $baseLabel')
        : baseLabel;
    final palette = FamiliarEditorialTheme.of(context);
    final textStyle = FamiliarEditorialType.meta(context);
    return Semantics(
      label: label,
      container: true,
      liveRegion: true,
      excludeSemantics: true,
      child: checks == 0
          ? Text(label, style: textStyle, textAlign: TextAlign.end)
          : Tooltip(
              message: label,
              excludeFromSemantics: true,
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  // Visible marker: demo checks must never look like real receipts.
                  if (status.synthetic)
                    Text(ru ? 'Демо' : 'Demo', style: textStyle),
                  SizedBox(
                    width: checks == 1 ? 16 : 23,
                    height: 16,
                    child: Stack(
                      children: [
                        for (var i = 0; i < checks; i++)
                          Positioned(
                            left: i * 7.0,
                            top: 0,
                            child: FamiliarIcon(
                              FamiliarGlyph.check,
                              size: 16,
                              color: kind == OutgoingStatusKind.read
                                  ? palette.accent
                                  : palette.meta,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
