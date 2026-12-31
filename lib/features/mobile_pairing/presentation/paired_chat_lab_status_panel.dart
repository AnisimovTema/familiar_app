import 'package:flutter/material.dart';

import '../../../shared/presentation/glass_panel.dart';
import '../../mobile_scoped/domain/mobile_scoped_conversation_repository.dart';
import '../domain/mobile_pairing.dart';
import 'paired_chat_lab_bloc.dart';

/// Read-only presentation of the route's verified synthetic observations.
/// A turn status is not delivery/read proof, an action result, or a grant.
class PairedChatLabStatusPanel extends StatelessWidget {
  const PairedChatLabStatusPanel({
    required this.state,
    required this.localSessionAvailable,
    super.key,
  });

  final PairedChatLabState state;
  final bool localSessionAvailable;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    String t(String en, String russian) => ru ? russian : en;
    final closed = state.revoked || !localSessionAvailable;
    final connection = closed
        ? t('Disconnected locally', 'Локально отключено')
        : state.sessionVerified
        ? t('Fixture session verified', 'Тестовый сеанс проверен')
        : state.busy
        ? t('Verifying fixture session…', 'Проверяем тестовый сеанс…')
        : t('Session not verified', 'Сеанс не подтверждён');
    final capability = closed
        ? t('No local access', 'Нет локального доступа')
        : state.selected == null
        ? t('No chat selected', 'Чат не выбран')
        : !state.capabilityVerified
        ? t('Chat capability not verified', 'Возможности чата не подтверждены')
        : state.canSend
        ? t('Synthetic text only', 'Только тестовый текст')
        : t('Read only', 'Только чтение');
    final String turn;
    if (closed) {
      turn = t('No active turn', 'Нет активного запроса');
    } else if (state.intent == null) {
      turn = t('No test turn submitted', 'Тестовый запрос не отправлен');
    } else if (state.busy) {
      turn = t('Checking test turn…', 'Получаем статус тестового запроса…');
    } else if (state.failure != null && state.canPoll) {
      turn = t(
        'Outcome unknown; check the same turn, do not resend.',
        'Исход неизвестен; проверьте тот же запрос, не отправляйте заново.',
      );
    } else if (state.failure != null) {
      turn = t('No confirmed result', 'Нет подтверждённого результата');
    } else {
      turn = switch (state.snapshot?.state) {
        MobileTextTurnState.pending => t(
          'Fixture reports pending; check the same turn.',
          'Контур сообщает об ожидании; проверьте тот же запрос.',
        ),
        MobileTextTurnState.completed => t(
          'Fixture returned a completed test reply.',
          'Контур завершил тестовый ответ.',
        ),
        MobileTextTurnState.failed => t(
          'Fixture returned a failed test turn.',
          'Контур вернул ошибку тестового запроса.',
        ),
        null => t('No confirmed result', 'Нет подтверждённого результата'),
      };
    }
    final theme = Theme.of(context);
    return GlassPanel(
      key: const Key('pairedLabDiagnostics'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t('Connection diagnostics', 'Состояние соединения'),
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Text(connection, key: const Key('pairedLabConnectionStatus')),
          const SizedBox(height: 4),
          Text(capability, key: const Key('pairedLabCapabilityStatus')),
          const SizedBox(height: 4),
          Semantics(
            liveRegion: true,
            child: Text(turn, key: const Key('pairedLabTurnStatus')),
          ),
          if (!closed && state.failure != null) ...[
            const SizedBox(height: 4),
            Text(
              _failure(state.failure!, t),
              key: const Key('pairedLabError'),
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (!closed &&
              state.snapshot?.state == MobileTextTurnState.failed &&
              state.snapshot?.error != null) ...[
            const SizedBox(height: 4),
            Text(
              _turnError(state.snapshot!.error!, t),
              key: const Key('pairedLabTurnError'),
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 8),
          Text(
            t(
              'Recipient delivery and read receipts are unavailable. Actions are not supported.',
              'Квитанции доставки и прочтения недоступны. Действия не поддерживаются.',
            ),
            key: const Key('pairedLabNoReceipts'),
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

String _failure(
  PairingFailureKind failure,
  String Function(String, String) t,
) => switch (failure) {
  PairingFailureKind.network => t(
    'Network unavailable',
    'Нет связи с контуром',
  ),
  PairingFailureKind.timeout => t(
    'Request timed out',
    'Истекло время ожидания',
  ),
  PairingFailureKind.unavailable => t(
    'Fixture unavailable',
    'Контур недоступен',
  ),
  PairingFailureKind.rateLimited => t(
    'Too many requests; wait before checking.',
    'Слишком много запросов; подождите перед проверкой.',
  ),
  PairingFailureKind.unauthorized ||
  PairingFailureKind.forbidden ||
  PairingFailureKind.notFound => t(
    'Access could not be verified',
    'Не удалось подтвердить доступ',
  ),
  PairingFailureKind.invalidEnrollment ||
  PairingFailureKind.expiredEnrollment ||
  PairingFailureKind.keyUnavailable ||
  PairingFailureKind.keyMismatch ||
  PairingFailureKind.invalidSignature ||
  PairingFailureKind.originMismatch ||
  PairingFailureKind.staleGeneration => t(
    'Session verification failed',
    'Не удалось подтвердить сеанс',
  ),
  PairingFailureKind.busy || PairingFailureKind.conflict => t(
    'Another operation or conflict',
    'Другая операция или конфликт',
  ),
  PairingFailureKind.protocol || PairingFailureKind.invalidRequest => t(
    'Fixture response or request rejected',
    'Запрос или ответ контура отклонён',
  ),
  PairingFailureKind.disposed => t('Session closed', 'Сеанс закрыт'),
};

String _turnError(
  MobileTextTurnError error,
  String Function(String, String) t,
) => switch (error) {
  MobileTextTurnError.timeout => t(
    'Fixture timed out',
    'Контур не успел ответить',
  ),
  MobileTextTurnError.transportFailed => t(
    'Fixture transport failed',
    'Ошибка тестового транспорта',
  ),
  MobileTextTurnError.invalidReply => t(
    'Fixture reply rejected',
    'Тестовый ответ отклонён',
  ),
  MobileTextTurnError.interrupted => t(
    'Fixture turn interrupted',
    'Тестовый запрос прерван',
  ),
};
