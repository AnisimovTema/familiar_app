import '../../../shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../domain/exact_plan_lab_ledger.dart';
import 'exact_plan_review_bloc.dart';

/// Displays frozen exact material, never a reconstructed natural-language
/// action. Choice buttons record a local demo selection only.
class ExactPlanReviewScreen extends StatelessWidget {
  const ExactPlanReviewScreen({required this.chatLabel, super.key});
  final String chatLabel;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final theme = Theme.of(context);
    return BlocBuilder<ExactPlanReviewBloc, ExactPlanReviewState>(
      builder: (context, state) {
        final review = state.review, plan = review.plan, scope = review.scope;
        final status = switch (state.status) {
          ExactPlanReviewStatus.pending =>
            ru ? 'Ожидает локального выбора' : 'Awaiting local choice',
          ExactPlanReviewStatus.selected =>
            state.localChoice!.choice == ExactPlanChoice.approve
                ? (ru
                      ? 'Локальный выбор: подтвердить (демо)'
                      : 'Local choice: approve (demo)')
                : (ru
                      ? 'Локальный выбор: отклонить (демо)'
                      : 'Local choice: reject (demo)'),
          ExactPlanReviewStatus.expired =>
            ru ? 'Срок проверки истёк' : 'Review expired',
          ExactPlanReviewStatus.failed =>
            ru ? 'Проверка недоступна' : 'Review unavailable',
        };
        void choose(ExactPlanChoice choice) {
          HapticFeedback.selectionClick();
          context.read<ExactPlanReviewBloc>().add(
            ExactPlanChoiceSelected(
              choice: choice,
              challengeId: review.challengeId,
              planDigest: review.planDigest,
              payloadDigest: review.payloadDigest,
            ),
          );
        }

        return GlassFeaturePage(
          title: ru ? 'Точный план · демо' : 'Exact plan · demo',
          children: [
            Text(
              chatLabel,
              key: const Key('exactPlanChatLabel'),
              style: theme.textTheme.titleMedium,
            ),
            Text(
              ru
                  ? 'Только синтетическая проверка. Нет подписи устройства, доказательства владельца или квитанции Core.'
                  : 'Synthetic review only. No device signature, owner proof or Core receipt.',
              key: const Key('exactPlanDisclosure'),
              style: theme.textTheme.labelMedium,
            ),
            const SizedBox(height: 8),
            GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    ru ? 'Точные данные плана' : 'Exact plan material',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  _Field(
                    label: ru ? 'Операция' : 'Operation',
                    value: plan.operation,
                    key: const Key('exactPlanOperation'),
                  ),
                  _Field(
                    label: ru ? 'Цель' : 'Target',
                    value: plan.target,
                    key: const Key('exactPlanTarget'),
                  ),
                  _Field(
                    label: ru
                        ? 'Значение (без преобразования)'
                        : 'Value (unmodified)',
                    value: plan.value,
                    key: const Key('exactPlanValue'),
                  ),
                  _Field(label: 'Plan ID', value: plan.planId),
                  _Field(
                    label: ru ? 'Ревизия' : 'Revision',
                    value: '${plan.revision}',
                  ),
                  _Field(
                    label: 'SHA-256 plan',
                    value: review.planDigest,
                    key: const Key('exactPlanDigest'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    ru ? 'Связанный контекст (демо)' : 'Bound context (demo)',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  _Field(label: 'Capability', value: 'action.authorize'),
                  _Field(label: 'Actor', value: plan.actorId),
                  _Field(label: 'Device', value: plan.deviceId),
                  _Field(label: 'Generation', value: '${plan.generation}'),
                  _Field(
                    label: ru ? 'Условный ID чата' : 'Fixture chat ID',
                    value: '${plan.chatId}',
                  ),
                  _Field(label: 'Session', value: scope.sessionId),
                  _Field(label: 'Grant epoch', value: scope.grantId),
                  _Field(label: 'Challenge', value: review.challengeId),
                  _Field(
                    label: 'Core binding SHA-256',
                    value: plan.coreBindingDigest,
                  ),
                  _Field(
                    label: ru
                        ? 'Условный отпечаток ключа'
                        : 'Fixture key fingerprint',
                    value: scope.keyFingerprint,
                  ),
                  _Field(
                    label: ru
                        ? 'Истекает (UTC timestamp)'
                        : 'Expires (UTC timestamp)',
                    value: '${review.expiresAt}',
                  ),
                  _Field(label: 'SHA-256 payload', value: review.payloadDigest),
                ],
              ),
            ),
            const SizedBox(height: 8),
            GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    ru ? 'Канонический план (ASCII)' : 'Canonical plan (ASCII)',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    review.canonicalPlanText,
                    key: const Key('exactPlanCanonical'),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      status,
                      key: const Key('exactPlanStatus'),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ru
                        ? 'Этот выбор ничего не разрешает и не выполняет. PIN и подпись устройства не заменяют подтверждение владельца.'
                        : 'This choice authorizes and executes nothing. PIN and device signatures do not replace owner approval.',
                    key: const Key('exactPlanNoExecution'),
                  ),
                  if (state.canChoose) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FamiliarOutlinedButton(
                          key: const Key('exactPlanReject'),
                          onPressed: () => choose(ExactPlanChoice.reject),
                          child: Text(
                            ru ? 'Отклонить (демо)' : 'Reject (demo)',
                          ),
                        ),
                        FamiliarFilledButton.tonal(
                          key: const Key('exactPlanApprove'),
                          onPressed: () => choose(ExactPlanChoice.approve),
                          child: Text(
                            ru ? 'Подтвердить (демо)' : 'Approve (demo)',
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value, super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        SelectableText(value, style: const TextStyle(fontFamily: 'monospace')),
      ],
    ),
  );
}
