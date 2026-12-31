import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_fields.dart';
import '../../../shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../../chat/domain/chat_repository.dart';
import '../../mobile_scoped/domain/mobile_scoped_conversation_repository.dart';
import 'paired_chat_lab_bloc.dart';

void openPairedChatLab(BuildContext context, PairedChatLabAccess access) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider(
        create: (_) => PairedChatLabBloc(access)..refresh(),
        child: const PairedChatLabScreen(),
      ),
    ),
  );
}

class PairedChatLabScreen extends StatefulWidget {
  const PairedChatLabScreen({super.key});
  @override
  State<PairedChatLabScreen> createState() => _PairedChatLabScreenState();
}

class _PairedChatLabScreenState extends State<PairedChatLabScreen> {
  final _text = TextEditingController();
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    String t(String en, String russian) => ru ? russian : en;
    final bloc = context.read<PairedChatLabBloc>();
    return BlocConsumer<PairedChatLabBloc, PairedChatLabState>(
      listenWhen: (previous, current) => !previous.revoked && current.revoked,
      listener: (_, _) => _text.clear(),
      builder: (context, state) => GlassFeaturePage(
        title: t('Paired chat lab', 'Связанный чат · лаборатория'),
        editorialHeader: true,
        maxContentWidth: 640,
        children: [
          Text(
            t(
              'Isolated HTTPS fixture · synthetic data only. No account, actions, real model or delivery receipts.',
              'Изолированный HTTPS-контур · только синтетические данные. Без аккаунта, действий, реальной модели и квитанций доставки.',
            ),
          ),
          const SizedBox(height: 12),
          if (state.revoked)
            Text(
              t(
                'Disconnected. A new approved lab session is required.',
                'Отключено. Нужен новый подтверждённый тестовый сеанс.',
              ),
              key: const Key('pairedLabRevoked'),
            )
          else ...[
            if (state.busy)
              Text(t('Waiting for fixture…', 'Ожидание контура…')),
            if (state.failure != null)
              Text(
                state.canPoll
                    ? t(
                        'Outcome unknown; check the same turn, do not resend.',
                        'Исход неизвестен; проверьте тот же запрос, не отправляйте заново.',
                      )
                    : t(
                        'Request unavailable · ${state.failure!.name}',
                        'Запрос недоступен · ${state.failure!.name}',
                      ),
                key: const Key('pairedLabError'),
              ),
            if (state.chats.isEmpty && !state.busy)
              Text(t('No granted chats.', 'Нет доступных чатов.')),
            for (final chat in state.chats)
              FamiliarTile(
                key: Key('pairedLabChat:${chat.id}'),
                title: Text(chat.title),
                trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                onTap: state.busy || state.canPoll
                    ? null
                    : () {
                        _text.clear();
                        bloc.select(chat);
                      },
              ),
            if (state.selected != null) ...[
              const SizedBox(height: 12),
              Text(
                state.selected!.title,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                state.canSend
                    ? t('Synthetic text only', 'Только тестовый текст')
                    : t('Read only', 'Только чтение'),
                key: const Key('pairedLabCapability'),
              ),
              for (final row in state.history)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: GlassPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.role == MessageRole.user
                              ? t(
                                  'User · stored history',
                                  'Пользователь · история',
                                )
                              : t(
                                  'Assistant · stored history',
                                  'Ассистент · история',
                                ),
                        ),
                        Text(
                          row.content,
                          key: Key('pairedLabHistory:${row.id}'),
                        ),
                      ],
                    ),
                  ),
                ),
              if (state.nextBefore != null)
                FamiliarOutlinedButton(
                  onPressed: state.busy ? null : bloc.more,
                  child: Text(t('Older', 'Ранее')),
                ),
              if (state.intent != null) ...[
                const SizedBox(height: 12),
                GlassPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t(
                          'Separate synthetic turn',
                          'Отдельный тестовый запрос',
                        ),
                      ),
                      Text(state.intent!.text),
                      if (state.snapshot?.reply != null)
                        Text(
                          state.snapshot!.reply!,
                          key: const Key('pairedLabReply'),
                        ),
                      if (state.snapshot?.state == MobileTextTurnState.failed)
                        Text(t('Fixture failed', 'Контур вернул ошибку')),
                      if (state.canPoll)
                        FamiliarOutlinedButton(
                          key: const Key('pairedLabPoll'),
                          onPressed: state.busy ? null : bloc.poll,
                          child: Text(t('Check same turn', 'Проверить запрос')),
                        ),
                    ],
                  ),
                ),
              ],
              if (state.canSend) ...[
                const SizedBox(height: 12),
                FamiliarTextField(
                  key: const Key('pairedLabInput'),
                  controller: _text,
                  maxLength: 3000,
                  minLines: 1,
                  maxLines: 4,
                  enabled: !state.busy && !state.canPoll,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: t('Synthetic test text', 'Тестовый текст'),
                  ),
                ),
                FamiliarFilledButton(
                  key: const Key('pairedLabSend'),
                  onPressed:
                      state.busy || state.canPoll || _text.text.trim().isEmpty
                      ? null
                      : () async {
                          final value = _text.text;
                          final previous = bloc.state.intent;
                          await bloc.send(value);
                          if (mounted &&
                              !identical(previous, bloc.state.intent) &&
                              bloc.state.intent?.text == value &&
                              _text.text == value) {
                            _text.clear();
                            setState(() {});
                          }
                        },
                  child: Text(t('Send to fixture', 'Отправить в контур')),
                ),
              ],
            ],
          ],
        ],
      ),
    );
  }
}
