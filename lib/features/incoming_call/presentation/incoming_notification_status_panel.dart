import 'package:flutter/material.dart';

import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:familiar/shared/presentation/familiar_editorial.dart';
import 'package:familiar/shared/presentation/familiar_icon.dart';

import '../domain/incoming_notification_status.dart';
import '../domain/incoming_call_review.dart';
import '../domain/call_decision_outbox.dart';
import 'incoming_notification_status_cubit.dart';
import '../data/local_notification_permission.dart';
import 'local_notification_permission_cubit.dart';
import 'incoming_invitation_panel.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

/// Dormant, read-only status preview. No toggle, settings link, permission
/// request, native callback, or route. All labels describe supplied state only.
final class IncomingNotificationStatusPanel extends StatelessWidget {
  const IncomingNotificationStatusPanel({
    this.status = const IncomingNotificationStatus(),
    super.key,
  });

  final IncomingNotificationStatus status;

  static String _text(BuildContext context, String en, String ru) =>
      Localizations.localeOf(context).languageCode == 'ru' ? ru : en;

  @override
  Widget build(BuildContext context) {
    final preference = switch (status.preference) {
      IncomingNotificationPreference.notConfigured => _text(
        context,
        'Not set up',
        'Не настроены',
      ),
      IncomingNotificationPreference.off => _text(context, 'Off', 'Выкл.'),
      IncomingNotificationPreference.requested => _text(
        context,
        'Requested · not active',
        'Запрошены · не активны',
      ),
    };
    final permission = switch (status.permission) {
      IncomingNotificationPermission.notChecked => _text(
        context,
        'Not checked',
        'Не проверено',
      ),
      IncomingNotificationPermission.unavailable => _text(
        context,
        'Unavailable',
        'Недоступно',
      ),
      IncomingNotificationPermission.notDetermined => _text(
        context,
        'Not requested',
        'Не запрошено',
      ),
      IncomingNotificationPermission.denied => _text(
        context,
        'Not allowed',
        'Не разрешено',
      ),
      IncomingNotificationPermission.authorized => _text(
        context,
        'Allowed',
        'Разрешено',
      ),
      IncomingNotificationPermission.limited => _text(
        context,
        'Limited',
        'Ограничено',
      ),
    };
    final provider = switch (status.provider) {
      IncomingNotificationProvider.notConfigured => _text(
        context,
        'Not configured',
        'Не настроен',
      ),
      IncomingNotificationProvider.unknown => _text(
        context,
        'Not checked',
        'Не проверен',
      ),
      IncomingNotificationProvider.offline => _text(
        context,
        'Offline',
        'Не в сети',
      ),
      IncomingNotificationProvider.unverified => _text(
        context,
        'Registration not verified',
        'Регистрация не подтверждена',
      ),
    };
    final review = switch (status.review) {
      IncomingCallReviewPhase.disabled => _text(
        context,
        'Not available',
        'Недоступно',
      ),
      IncomingCallReviewPhase.idle || IncomingCallReviewPhase.noOffer => _text(
        context,
        'No invitation',
        'Нет приглашения',
      ),
      IncomingCallReviewPhase.loading => _text(
        context,
        'Checking invitation',
        'Проверка приглашения',
      ),
      IncomingCallReviewPhase.offerAvailable => _text(
        context,
        'Invitation for review',
        'Приглашение на проверку',
      ),
      IncomingCallReviewPhase.draftPrepared => _text(
        context,
        'Local decision draft',
        'Локальный черновик ответа',
      ),
      IncomingCallReviewPhase.unavailable => _text(
        context,
        'Review unavailable',
        'Проверка недоступна',
      ),
    };
    final decision = switch (status.decision) {
      null => _text(context, 'No decision', 'Нет решения'),
      CallIntentStatus.prepared => _text(
        context,
        'Local draft, not sent',
        'Локальный черновик, не отправлен',
      ),
      CallIntentStatus.uncertain => _text(
        context,
        'Result unknown',
        'Результат неизвестен',
      ),
      CallIntentStatus.recordedByCore => _text(
        context,
        'Decision recorded; no call confirmed',
        'Решение записано; звонок не подтверждён',
      ),
      CallIntentStatus.rejectedByCore => _text(
        context,
        'Decision rejected',
        'Решение отклонено',
      ),
      CallIntentStatus.notAppliedByCore => _text(
        context,
        'Decision not applied',
        'Решение не применено',
      ),
      CallIntentStatus.cancelledLocally => _text(
        context,
        'Draft cancelled locally',
        'Черновик отменён локально',
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FamiliarTile(
          key: const Key('incomingNotificationPreference'),
          contentPadding: EdgeInsets.zero,
          leading: const FamiliarIcon(FamiliarGlyph.notificationsNone),
          title: Text(
            _text(
              context,
              'Incoming call notifications',
              'Уведомления о звонках',
            ),
            style: FamiliarEditorialType.item(context),
          ),
          subtitle: Text(
            preference,
            style: FamiliarEditorialType.secondary(context),
          ),
        ),
        const FamiliarEditorialDivider(),
        FamiliarTile(
          key: const Key('incomingNotificationPermission'),
          contentPadding: EdgeInsets.zero,
          title: Text(
            _text(context, 'System permission', 'Разрешение системы'),
            style: FamiliarEditorialType.item(context),
          ),
          subtitle: Text(
            permission,
            style: FamiliarEditorialType.secondary(context),
          ),
        ),
        const FamiliarEditorialDivider(),
        FamiliarTile(
          key: const Key('incomingNotificationProvider'),
          contentPadding: EdgeInsets.zero,
          title: Text(
            _text(context, 'Remote registration', 'Удалённая регистрация'),
            style: FamiliarEditorialType.item(context),
          ),
          subtitle: Text(
            provider,
            style: FamiliarEditorialType.secondary(context),
          ),
        ),
        FamiliarTile(
          key: const Key('incomingCallReview'),
          contentPadding: EdgeInsets.zero,
          leading: const FamiliarIcon(FamiliarGlyph.chatBubbleOutline),
          title: Text(
            _text(context, 'Incoming invitation', 'Входящее приглашение'),
          ),
          subtitle: Text(review),
        ),
        FamiliarTile(
          key: const Key('incomingCallDecision'),
          contentPadding: EdgeInsets.zero,
          leading: const FamiliarIcon(FamiliarGlyph.checklistRtl),
          title: Text(_text(context, 'Decision', 'Решение')),
          subtitle: Text(decision),
        ),
        FamiliarTile(
          key: const Key('incomingCallMedia'),
          contentPadding: EdgeInsets.zero,
          leading: const FamiliarIcon(FamiliarGlyph.micNone),
          title: Text(_text(context, 'Call audio', 'Звук звонка')),
          subtitle: Text(_text(context, 'Not connected', 'Не подключён')),
        ),
        const SizedBox(height: 8),
        Text(
          _text(
            context,
            'Incoming calls are not available yet.',
            'Входящие звонки пока недоступны.',
          ),
          key: const Key('incomingNotificationUnavailable'),
          style: FamiliarEditorialType.secondary(context),
        ),
      ],
    );
  }
}

/// Route-local demo choice and separately observed OS permission; neither
/// authorizes registration, decision or audio. A request requires its button.
final class IncomingNotificationDemoSettings extends StatefulWidget {
  const IncomingNotificationDemoSettings({
    this.permissionPort = const PlatformLocalNotificationPermission(),
    super.key,
  });
  final LocalNotificationPermission permissionPort;
  @override
  State<IncomingNotificationDemoSettings> createState() =>
      _IncomingNotificationDemoSettingsState();
}

final class _IncomingNotificationDemoSettingsState
    extends State<IncomingNotificationDemoSettings>
    with WidgetsBindingObserver {
  late final LocalNotificationPermissionCubit _permission;
  @override
  void initState() {
    super.initState();
    _permission = LocalNotificationPermissionCubit(widget.permissionPort);
    WidgetsBinding.instance.addObserver(this);
    if (WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _permission.resume();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _permission.resume();
    } else {
      _permission.suspend();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _permission.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) _permission.suspend();
    },
    child: BlocProvider(
      create: (_) => IncomingNotificationStatusCubit(),
      child:
          BlocBuilder<
            IncomingNotificationStatusCubit,
            IncomingNotificationStatus
          >(
            builder: (context, status) =>
                BlocBuilder<
                  LocalNotificationPermissionCubit,
                  LocalNotificationPermissionState
                >(
                  bloc: _permission,
                  builder: (context, local) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FamiliarSwitchTile(
                        key: const Key('incomingNotificationDemoChoice'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          IncomingNotificationStatusPanel._text(
                            context,
                            'Try notification preference (demo)',
                            'Пример настройки уведомлений (демо)',
                          ),
                        ),
                        subtitle: Text(
                          IncomingNotificationStatusPanel._text(
                            context,
                            'Only this screen; does not change system permission.',
                            'Только на этом экране; не меняет разрешение системы.',
                          ),
                        ),
                        value:
                            status.preference ==
                            IncomingNotificationPreference.requested,
                        onChanged: context
                            .read<IncomingNotificationStatusCubit>()
                            .setDemoPreference,
                      ),
                      IncomingNotificationStatusPanel(
                        status: IncomingNotificationStatus(
                          preference: status.preference,
                          permission: local.permission,
                        ),
                      ),
                      if (local.busy)
                        Text(
                          IncomingNotificationStatusPanel._text(
                            context,
                            'Checking system permission…',
                            'Проверяем разрешение системы…',
                          ),
                          key: const Key('incomingPermissionPending'),
                        ),
                      if (local.canRequest)
                        FamiliarButton(
                          key: const Key('incomingPermissionRequest'),
                          kind: FamiliarButtonKind.outline,
                          onPressed: _permission.requestExplicitly,
                          child: Text(
                            IncomingNotificationStatusPanel._text(
                              context,
                              'Allow notifications on this device',
                              'Разрешить уведомления на устройстве',
                            ),
                          ),
                        ),
                      const IncomingInvitationPanel(),
                      if (!local.busy)
                        FamiliarButton(
                          key: const Key('incomingPermissionRefresh'),
                          kind: FamiliarButtonKind.plain,
                          onPressed: _permission.refresh,
                          child: Text(
                            IncomingNotificationStatusPanel._text(
                              context,
                              'Refresh system permission',
                              'Обновить разрешение системы',
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
          ),
    ),
  );
}
