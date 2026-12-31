import '../../../shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../domain/development.dart';
import 'development_bloc.dart';
import 'development_labels.dart';
import 'skill_screen.dart';
import 'training_screen.dart';

/// Compact two tiles are part of the existing four-block Memory screen.
class DevelopmentTiles extends StatelessWidget {
  const DevelopmentTiles({super.key});
  @override
  Widget build(BuildContext context) {
    final bloc = context.read<DevelopmentBloc?>();
    if (bloc == null) return const _DevelopmentTilePair();
    return BlocBuilder<DevelopmentBloc, DevelopmentState>(
      bloc: bloc,
      builder: (context, state) => _DevelopmentTilePair(state: state),
    );
  }
}

class _DevelopmentTilePair extends StatelessWidget {
  const _DevelopmentTilePair({this.state});
  final DevelopmentState? state;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      GlassPanel(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: FamiliarTile(
          key: const Key('memorySkillsTile'),
          leading: const Icon(Icons.psychology_outlined),
          title: Text(skillsHeading(context)),
          subtitle: Text(
            state == null
                ? devText(
                    context,
                    'Local demo unavailable',
                    'Локальное демо недоступно',
                  )
                : devText(
                    context,
                    '${state!.skills.where((item) => !item.archived).length} skills · ${state!.skillCount(SkillStatus.review)} for review',
                    '${state!.skills.where((item) => !item.archived).length} скиллов · ${state!.skillCount(SkillStatus.review)} на проверке',
                  ),
          ),
          trailing: const Icon(Icons.chevron_right),
          enabled: state != null,
          onTap: state == null ? null : () => openSkills(context),
        ),
      ),
      const SizedBox(height: 8),
      GlassPanel(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: FamiliarTile(
          key: const Key('memoryTrainingTile'),
          leading: const Icon(Icons.school_outlined),
          title: Text(trainingHeading(context)),
          subtitle: Text(
            state == null
                ? devText(
                    context,
                    'Local demo unavailable',
                    'Локальное демо недоступно',
                  )
                : devText(
                    context,
                    '${state!.trainingCount(TrainingStatus.inProgress)} in progress · ${state!.trainingCount(TrainingStatus.review)} for review',
                    '${state!.trainingCount(TrainingStatus.inProgress)} в работе · ${state!.trainingCount(TrainingStatus.review)} на проверке',
                  ),
          ),
          trailing: const Icon(Icons.chevron_right),
          enabled: state != null,
          onTap: state == null ? null : () => openTraining(context),
        ),
      ),
    ],
  );
}
