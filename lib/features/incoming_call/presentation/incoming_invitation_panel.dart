import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_editorial.dart';
import '../../../shared/presentation/familiar_icon.dart';
import '../domain/incoming_call_review.dart';
import 'incoming_invitation_cubit.dart';

/// No fixture is mounted by the application; test hosts may inject a locally
/// constructed domain-only controller. This widget never calls a transport.
final class IncomingInvitationPanel extends StatefulWidget {
  const IncomingInvitationPanel({this.createController, super.key});
  final IncomingInvitationCubit Function()? createController;
  @override
  State<IncomingInvitationPanel> createState() =>
      _IncomingInvitationPanelState();
}

final class _IncomingInvitationPanelState extends State<IncomingInvitationPanel>
    with WidgetsBindingObserver {
  late final IncomingInvitationCubit _c;
  String t(BuildContext c, String en, String ru) =>
      Localizations.localeOf(c).languageCode == 'ru' ? ru : en;
  @override
  void initState() {
    super.initState();
    _c = widget.createController?.call() ?? IncomingInvitationCubit();
    WidgetsBinding.instance.addObserver(this);
    if (WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _c.resume();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _c.resume();
    } else {
      _c.suspend();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) {
        _c.suspend();
      }
    },
    child: BlocBuilder<IncomingInvitationCubit, InvitationViewState>(
      bloc: _c,
      builder: (context, state) {
        final label = switch (state.phase) {
          InvitationViewPhase.disabled => t(
            context,
            'Invitation service not connected',
            'Служба приглашений не подключена',
          ),
          InvitationViewPhase.idle => t(
            context,
            'Check for a verified invitation',
            'Проверить приглашения',
          ),
          InvitationViewPhase.checking => t(context, 'Checking…', 'Проверка…'),
          InvitationViewPhase.invitation => t(
            context,
            'Verified invitation · caller name not supplied',
            'Проверенное приглашение · имя не передано',
          ),
          InvitationViewPhase.draft => t(
            context,
            'Local decision draft · not sent',
            'Черновик решения · не отправлен',
          ),
          InvitationViewPhase.queued => t(
            context,
            'Decision saved locally · not sent',
            'Решение сохранено локально · не отправлено',
          ),
          InvitationViewPhase.recoveryRequired => t(
            context,
            'Invitation no longer available · unsent decision can be cancelled',
            'Приглашение недоступно · неотправленное решение можно отменить',
          ),
          InvitationViewPhase.recoveryBlocked => t(
            context,
            'Decision recovery requires fresh authorized review · nothing sent here',
            'Восстановление решения требует новой авторизации · здесь ничего не отправлено',
          ),
          InvitationViewPhase.cancelled => t(
            context,
            'Local decision cancelled · not sent',
            'Локальное решение отменено · не отправлено',
          ),
          InvitationViewPhase.noOffer => t(
            context,
            'No current invitation',
            'Нет активного приглашения',
          ),
          InvitationViewPhase.unavailable => t(
            context,
            'Invitation or decision unavailable · may have expired or been cancelled',
            'Приглашение или решение недоступно · возможно, истекло или отменено',
          ),
        };
        final choice = state.choice == CallReviewChoice.accept
            ? t(context, 'Accept', 'Принять')
            : t(context, 'Decline', 'Отклонить');
        return FamiliarEditorialSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FamiliarTile(
                contentPadding: EdgeInsets.zero,
                leading: const FamiliarIcon(FamiliarGlyph.notificationsNone),
                title: Text(
                  t(
                    context,
                    'Incoming invitation review',
                    'Проверка входящего приглашения',
                  ),
                  style: FamiliarEditorialType.item(context),
                ),
                subtitle: Text(
                  label,
                  key: const Key('invitationReviewPhase'),
                  style: FamiliarEditorialType.secondary(context),
                ),
              ),
              Text(
                t(
                  context,
                  'Call audio not connected',
                  'Звук звонка не подключён',
                ),
                key: const Key('invitationMediaStatus'),
                style: FamiliarEditorialType.secondary(context),
              ),
              if (state.choice != null)
                Text(choice, style: FamiliarEditorialType.item(context)),
              if ([
                InvitationViewPhase.idle,
                InvitationViewPhase.noOffer,
                InvitationViewPhase.cancelled,
                InvitationViewPhase.unavailable,
              ].contains(state.phase))
                FamiliarButton(
                  key: const Key('invitationRefresh'),
                  kind: FamiliarButtonKind.plain,
                  onPressed: () => _c.refresh(state),
                  child: Text(
                    t(context, 'Check invitations', 'Проверить приглашения'),
                  ),
                ),
              if (state.phase == InvitationViewPhase.invitation) ...[
                FamiliarButton(
                  key: const Key('invitationAccept'),
                  kind: FamiliarButtonKind.outline,
                  onPressed: () => _c.choose(state, CallReviewChoice.accept),
                  child: Text(t(context, 'Accept', 'Принять')),
                ),
                FamiliarButton(
                  key: const Key('invitationDecline'),
                  kind: FamiliarButtonKind.plain,
                  onPressed: () => _c.choose(state, CallReviewChoice.decline),
                  child: Text(t(context, 'Decline', 'Отклонить')),
                ),
              ],
              if (state.phase == InvitationViewPhase.draft) ...[
                FamiliarButton(
                  key: const Key('invitationQueue'),
                  kind: FamiliarButtonKind.outline,
                  onPressed: () => _c.queue(state),
                  child: Text(
                    t(
                      context,
                      'Save decision locally',
                      'Сохранить решение локально',
                    ),
                  ),
                ),
                FamiliarButton(
                  key: const Key('invitationCancelDraft'),
                  kind: FamiliarButtonKind.plain,
                  onPressed: () => _c.cancelDraft(state),
                  child: Text(t(context, 'Cancel draft', 'Отменить черновик')),
                ),
              ],
              if (state.phase == InvitationViewPhase.queued ||
                  state.phase == InvitationViewPhase.recoveryRequired)
                FamiliarButton(
                  key: const Key('invitationCancelQueued'),
                  kind: FamiliarButtonKind.plain,
                  onPressed: () => _c.cancelQueued(state),
                  child: Text(
                    t(
                      context,
                      'Cancel local decision',
                      'Отменить локальное решение',
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}
