import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../../chat/domain/chat_repository.dart';
import 'delegated_read_lab_bloc.dart';

void openDelegatedReadLab(BuildContext context, DelegatedReadLabAccess access) {
  final review = access.review;
  if (review == null || !access.available) return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider(
        create: (_) => DelegatedReadLabBloc(access, review),
        child: const DelegatedReadLabScreen(),
      ),
    ),
  );
}

class DelegatedReadLabScreen extends StatelessWidget {
  const DelegatedReadLabScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    String t(String en, String russian) => ru ? russian : en;
    final bloc = context.read<DelegatedReadLabBloc>();
    return BlocBuilder<DelegatedReadLabBloc, DelegatedReadLabState>(
      builder: (_, state) => GlassFeaturePage(
        title: t('Delegated read lab', 'Сеанс чтения · лаборатория'),
        editorialHeader: true,
        maxContentWidth: 640,
        children: [
          Text(
            t(
              'Private synthetic HTTPS fixture. Mock OS key only; no real owner or hardware authority.',
              'Приватный тестовый HTTPS-контур. Только имитация ключа ОС; без реальной авторизации и аппаратного ключа.',
            ),
          ),
          const SizedBox(height: 12),
          if (state.stage == DelegatedLabStage.review) ...[
            GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t(
                      'Approve one read-only test session',
                      'Подтвердите один тестовый сеанс только для чтения',
                    ),
                  ),
                  Text(
                    t(
                      'Device · generation ${bloc.review.generation}',
                      'Устройство · поколение ${bloc.review.generation}',
                    ),
                  ),
                  SelectableText(bloc.review.deviceId),
                  Text(t('Session', 'Сеанс')),
                  SelectableText(bloc.review.sessionId),
                  Text(
                    t(
                      'Only chat IDs: ${bloc.review.readChatIds.join(', ')}',
                      'Только чаты: ${bloc.review.readChatIds.join(', ')}',
                    ),
                  ),
                  Text(
                    t(
                      'Expires: ${DateTime.fromMillisecondsSinceEpoch(bloc.review.expiresAt * 1000, isUtc: true).toLocal()}',
                      'Истекает: ${DateTime.fromMillisecondsSinceEpoch(bloc.review.expiresAt * 1000, isUtc: true).toLocal()}',
                    ),
                  ),
                  Text(
                    t(
                      'Reviewed request key SHA-256',
                      'Отпечаток ключа запроса SHA-256',
                    ),
                  ),
                  SelectableText(bloc.review.requestFingerprint),
                  Text(t('Exact plan digest', 'Хеш точного плана')),
                  SelectableText(bloc.review.digest),
                ],
              ),
            ),
            const SizedBox(height: 8),
            FamiliarFilledButton(
              key: const Key('delegatedLabApprove'),
              onPressed: bloc.approve,
              child: Text(
                t('Approve test read session', 'Подтвердить тестовое чтение'),
              ),
            ),
            FamiliarOutlinedButton(
              key: const Key('delegatedLabCancel'),
              onPressed: bloc.disconnect,
              child: Text(t('Cancel', 'Отмена')),
            ),
          ] else if (state.stage == DelegatedLabStage.closed) ...[
            Text(
              state.revoked
                  ? t(
                      'Server confirmed session revocation.',
                      'Сервер подтвердил отзыв сеанса.',
                    )
                  : state.revokeUnconfirmed
                  ? t(
                      'Disconnected locally. Server revocation not confirmed.',
                      'Локально отключено. Отзыв на сервере не подтверждён.',
                    )
                  : t(
                      'Disconnected. A new approved lab session is required.',
                      'Отключено. Нужен новый подтверждённый тестовый сеанс.',
                    ),
              key: const Key('delegatedLabClosed'),
            ),
          ] else if (state.stage == DelegatedLabStage.connected) ...[
            Text(
              t('Read-only test session', 'Тестовый сеанс только для чтения'),
              key: const Key('delegatedLabConnected'),
            ),
            for (final id in bloc.review.readChatIds)
              FamiliarTile(
                key: Key('delegatedLabChat:$id'),
                title: Text(t('Granted chat $id', 'Разрешённый чат $id')),
                onTap: () => bloc.read(id),
              ),
            if (state.selected != null) ...[
              const SizedBox(height: 12),
              Text(t('Stored fixture history', 'Сохранённая тестовая история')),
              for (final row in state.history)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: GlassPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.role == MessageRole.user
                              ? t('User', 'Пользователь')
                              : t('Assistant', 'Ассистент'),
                        ),
                        Text(
                          row.content,
                          key: Key('delegatedLabHistory:${row.id}'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 12),
            FamiliarOutlinedButton(
              key: const Key('delegatedLabRevoke'),
              onPressed: bloc.revoke,
              child: Text(
                t(
                  'Revoke this test session on server',
                  'Отозвать этот тестовый сеанс на сервере',
                ),
              ),
            ),
            FamiliarOutlinedButton(
              key: const Key('delegatedLabDisconnect'),
              onPressed: bloc.disconnect,
              child: Text(t('Disconnect locally', 'Отключиться локально')),
            ),
          ] else ...[
            Text(t('Waiting for fixture…', 'Ожидание контура…')),
            FamiliarOutlinedButton(
              key: const Key('delegatedLabCancel'),
              onPressed: bloc.disconnect,
              child: Text(t('Disconnect locally', 'Отключиться локально')),
            ),
          ],
        ],
      ),
    );
  }
}
