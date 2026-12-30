import 'package:familiar/shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_controls.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../domain/memory.dart';
import 'memory_bloc.dart';
import 'memory_detail_screen.dart';
import 'memory_labels.dart';
import 'memory_navigation.dart';

void openKnowledgeGraph(BuildContext context) {
  context.read<MemoryBloc>().add(const MemoryGraphRequested());
  pushMemoryRoute(context, const KnowledgeGraphScreen());
}

class KnowledgeGraphScreen extends StatefulWidget {
  const KnowledgeGraphScreen({super.key});
  @override
  State<KnowledgeGraphScreen> createState() => _KnowledgeGraphScreenState();
}

class _KnowledgeGraphScreenState extends State<KnowledgeGraphScreen> {
  bool _showTextList = false;
  @override
  Widget build(BuildContext context) => BlocBuilder<MemoryBloc, MemoryState>(
    builder: (context, state) {
      final graph = state.graph;
      final selected = state.selectedId == null
          ? null
          : state.details[state.selectedId];
      return GlassFeaturePage(
        title: graphHeading(context),
        children: [
          Text(
            memoryDemo(context),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          if (state.failed) const MemoryFailureNotice(),
          if (graph == null)
            FamiliarOutlinedButton(
              key: const Key('memoryGraphRetry'),
              onPressed: () =>
                  context.read<MemoryBloc>().add(const MemoryGraphRequested()),
              child: Text(
                memoryText(context, 'Load demo graph', 'Загрузить демо-граф'),
              ),
            )
          else ...[
            GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    memoryCounts(context, state.summary),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    memoryText(
                      context,
                      'Illustrative 3D layout; lines are explicit fixture relationships. Distance is not semantic similarity or BGE-M3 output.',
                      'Условная 3D-раскладка; линии — явные демо-связи. Расстояние не означает смысловое сходство или результат BGE-M3.',
                    ),
                  ),
                  const SizedBox(height: 8),
                  MemoryGraphCanvas(
                    graph: graph,
                    camera: state.camera,
                    selectedId: state.selectedId,
                    onCameraChanged: (camera) => context.read<MemoryBloc>().add(
                      MemoryCameraChanged(camera),
                    ),
                    onSelected: (id) =>
                        context.read<MemoryBloc>().add(MemoryNodeSelected(id)),
                  ),
                  const SizedBox(height: 8),
                  _GraphControls(camera: state.camera),
                  const SizedBox(height: 8),
                  Text(
                    memoryText(
                      context,
                      'Drag to rotate, pinch to zoom, tap a node to select.',
                      'Проведи пальцем для вращения, сведи или разведи пальцы для масштаба, нажми на узел для выбора.',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final group in MemoryGroup.values)
                        if (graph.nodes.any((node) => node.group == group))
                          Text(
                            '${memoryGroup(context, group)} · ${graph.nodes.where((node) => node.group == group).length}',
                            style: TextStyle(
                              color: _groupColor(context, group),
                            ),
                          ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (selected != null)
              GlassPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      memoryText(context, 'Selected fact', 'Выбранный факт'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      selected.record.fact,
                      key: const Key('memoryGraphSelected'),
                    ),
                    MemoryRecordMetadata(record: selected.record),
                    const SizedBox(height: 4),
                    Text(
                      memoryText(
                        context,
                        '${selected.related.length} explicit links',
                        '${selected.related.length} явных связей',
                      ),
                    ),
                    for (final linked in selected.related)
                      FamiliarTextButton(
                        key: Key('memoryGraphRelated:${linked.record.id}'),
                        onPressed: () => context.read<MemoryBloc>().add(
                          MemoryNodeSelected(linked.record.id),
                        ),
                        child: Text(
                          '${linked.record.fact} · ${memoryRelation(context, linked.relation)}',
                        ),
                      ),
                    FamiliarOutlinedButton(
                      key: const Key('memoryGraphOpenFact'),
                      onPressed: () =>
                          openMemoryDetail(context, selected.record.id),
                      child: Text(
                        memoryText(context, 'Open fact', 'Открыть факт'),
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
                  FamiliarTextButton.icon(
                    key: const Key('memoryGraphListToggle'),
                    icon: FamiliarIcon(
                      _showTextList
                          ? FamiliarGlyph.expandLess
                          : FamiliarGlyph.list,
                    ),
                    label: Text(
                      _showTextList
                          ? memoryText(
                              context,
                              'Hide textual node list',
                              'Скрыть текстовый список узлов',
                            )
                          : memoryText(
                              context,
                              'Show textual node list',
                              'Показать текстовый список узлов',
                            ),
                    ),
                    onPressed: () =>
                        setState(() => _showTextList = !_showTextList),
                  ),
                  if (_showTextList)
                    for (final node in graph.nodes)
                      FamiliarTile(
                        key: Key('memoryGraphNode:${node.id}'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(node.label),
                        subtitle: Text(memoryGroup(context, node.group)),
                        selected: state.selectedId == node.id,
                        leading: FamiliarIcon(
                          FamiliarGlyph.circle,
                          size: 14,
                          color: _groupColor(context, node.group),
                        ),
                        onTap: () => context.read<MemoryBloc>().add(
                          MemoryNodeSelected(node.id),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

class _GraphControls extends StatelessWidget {
  const _GraphControls({required this.camera});
  final GraphCamera camera;
  @override
  Widget build(BuildContext context) {
    final bloc = context.read<MemoryBloc>();
    void change(GraphCamera next) => bloc.add(MemoryCameraChanged(next));
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 4,
      runSpacing: 4,
      children: [
        FamiliarIconButton(
          key: const Key('graphRotateLeft'),
          tooltip: memoryText(context, 'Rotate left', 'Повернуть влево'),
          onPressed: () => change(camera.rotate(-.25, 0)),
          icon: const FamiliarIcon(FamiliarGlyph.rotateLeft),
        ),
        FamiliarIconButton(
          key: const Key('graphRotateRight'),
          tooltip: memoryText(context, 'Rotate right', 'Повернуть вправо'),
          onPressed: () => change(camera.rotate(.25, 0)),
          icon: const FamiliarIcon(FamiliarGlyph.rotateRight),
        ),
        FamiliarIconButton(
          key: const Key('graphRotateUp'),
          tooltip: memoryText(context, 'Tilt up', 'Наклонить вверх'),
          onPressed: () => change(camera.rotate(0, -.2)),
          icon: const FamiliarIcon(FamiliarGlyph.keyboardArrowUp),
        ),
        FamiliarIconButton(
          key: const Key('graphRotateDown'),
          tooltip: memoryText(context, 'Tilt down', 'Наклонить вниз'),
          onPressed: () => change(camera.rotate(0, .2)),
          icon: const FamiliarIcon(FamiliarGlyph.keyboardArrowDown),
        ),
        FamiliarIconButton(
          key: const Key('graphZoomOut'),
          tooltip: memoryText(context, 'Zoom out', 'Отдалить'),
          onPressed: camera.zoom <= GraphCamera.minZoom
              ? null
              : () => change(camera.withZoom(camera.zoom - .2)),
          icon: const FamiliarIcon(FamiliarGlyph.remove),
        ),
        FamiliarIconButton(
          key: const Key('graphZoomIn'),
          tooltip: memoryText(context, 'Zoom in', 'Приблизить'),
          onPressed: camera.zoom >= GraphCamera.maxZoom
              ? null
              : () => change(camera.withZoom(camera.zoom + .2)),
          icon: const FamiliarIcon(FamiliarGlyph.add),
        ),
        FamiliarIconButton(
          key: const Key('graphReset'),
          tooltip: memoryText(context, 'Reset view', 'Сбросить вид'),
          onPressed: () => change(const GraphCamera()),
          icon: const FamiliarIcon(FamiliarGlyph.centerFocusStrong),
        ),
        Text(
          '${(camera.zoom * 100).round()}%',
          key: const Key('graphZoomValue'),
        ),
      ],
    );
  }
}

Color _groupColor(BuildContext context, MemoryGroup group) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return (dark
      ? const [
          Color(0xFFF9B9D2),
          Color(0xFF9DE0BE),
          Color(0xFFB7C7FF),
          Color(0xFFFFD49E),
        ]
      : const [
          Color(0xFF9E3D68),
          Color(0xFF26714D),
          Color(0xFF52649C),
          Color(0xFF965A15),
        ])[group.index];
}

class ProjectedMemoryNode {
  const ProjectedMemoryNode(
    this.id,
    this.center,
    this.depth,
    this.radius,
    this.group,
  );
  final String id;
  final Offset center;
  final double depth, radius;
  final MemoryGroup group;
}

/// Same projection for painting and hit testing, depth-sorted back to front.
List<ProjectedMemoryNode> projectGraph(
  MemoryGraph graph,
  GraphCamera camera,
  Size size,
) {
  final scale = math.min(size.width, size.height) * .40;
  final center = Offset(size.width / 2, size.height / 2);
  final projected = [
    for (final node in graph.nodes) _projectNode(node, camera, center, scale),
  ];
  projected.sort((a, b) => b.depth.compareTo(a.depth));
  return projected;
}

ProjectedMemoryNode _projectNode(
  MemoryNode node,
  GraphCamera camera,
  Offset center,
  double scale,
) {
  final p = camera.project(node.position);
  return ProjectedMemoryNode(
    node.id,
    center + Offset(p.x * scale, p.y * scale),
    p.z,
    (6 - p.z * 1.25).clamp(4.0, 8.0).toDouble(),
    node.group,
  );
}

String? graphHitTest(List<ProjectedMemoryNode> nodes, Offset position) {
  String? picked;
  var best = double.infinity;
  // Front-most wins exact distance ties.
  for (final node in nodes.reversed) {
    final distance = (node.center - position).distance;
    if (distance <= math.max(18, node.radius + 8) && distance < best) {
      best = distance;
      picked = node.id;
    }
  }
  return picked;
}

class MemoryGraphCanvas extends StatefulWidget {
  const MemoryGraphCanvas({
    required this.graph,
    required this.camera,
    required this.selectedId,
    required this.onCameraChanged,
    required this.onSelected,
    super.key,
  });
  final MemoryGraph graph;
  final GraphCamera camera;
  final String? selectedId;
  final ValueChanged<GraphCamera> onCameraChanged;
  final ValueChanged<String> onSelected;
  @override
  State<MemoryGraphCanvas> createState() => _MemoryGraphCanvasState();
}

class _MemoryGraphCanvasState extends State<MemoryGraphCanvas> {
  late GraphCamera _camera;
  double _startZoom = 1;
  @override
  void initState() {
    super.initState();
    _camera = widget.camera;
  }

  @override
  void didUpdateWidget(covariant MemoryGraphCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.camera.yaw != widget.camera.yaw ||
        oldWidget.camera.pitch != widget.camera.pitch ||
        oldWidget.camera.zoom != widget.camera.zoom) {
      _camera = widget.camera;
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = Size(
        constraints.maxWidth,
        constraints.maxWidth >= 560 ? 360 : 300,
      );
      final scheme = Theme.of(context).colorScheme;
      final highContrast = MediaQuery.highContrastOf(context);
      return Semantics(
        label: memoryText(
          context,
          'Interactive illustrative knowledge graph',
          'Интерактивный условный граф знаний',
        ),
        hint: memoryText(
          context,
          'Use rotation controls or textual node list for accessible navigation.',
          'Для доступной навигации используй кнопки вращения или текстовый список узлов.',
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: ColoredBox(
            color: scheme.surface.withValues(alpha: .65),
            child: GestureDetector(
              key: const Key('memoryGraphCanvas'),
              behavior: HitTestBehavior.opaque,
              onScaleStart: (_) => _startZoom = _camera.zoom,
              onScaleUpdate: (details) => setState(() {
                _camera = _camera
                    .rotate(
                      details.focalPointDelta.dx * .012,
                      details.focalPointDelta.dy * .012,
                    )
                    .withZoom(_startZoom * details.scale);
              }),
              onScaleEnd: (_) => widget.onCameraChanged(_camera),
              onTapUp: (details) {
                final id = graphHitTest(
                  projectGraph(widget.graph, _camera, size),
                  details.localPosition,
                );
                if (id != null) widget.onSelected(id);
              },
              child: CustomPaint(
                size: size,
                painter: _GraphPainter(
                  graph: widget.graph,
                  camera: _camera,
                  selected: widget.selectedId,
                  colors: [
                    for (final group in MemoryGroup.values)
                      _groupColor(context, group),
                  ],
                  edgeColor: scheme.onSurface.withValues(
                    alpha: highContrast ? .85 : .30,
                  ),
                  selectedColor: scheme.primary,
                  highContrast: highContrast,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({
    required this.graph,
    required this.camera,
    required this.selected,
    required this.colors,
    required this.edgeColor,
    required this.selectedColor,
    required this.highContrast,
  });
  final MemoryGraph graph;
  final GraphCamera camera;
  final String? selected;
  final List<Color> colors;
  final Color edgeColor, selectedColor;
  final bool highContrast;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final nodes = projectGraph(graph, camera, size);
    final byId = {for (final node in nodes) node.id: node};
    for (final edge in graph.edges) {
      final from = byId[edge.from], to = byId[edge.to];
      if (from == null || to == null) continue;
      final highlighted = edge.from == selected || edge.to == selected;
      canvas.drawLine(
        from.center,
        to.center,
        Paint()
          ..color = highlighted ? selectedColor : edgeColor
          ..strokeWidth = highlighted
              ? 2.3
              : highContrast
              ? 1.8
              : 1.0,
      );
    }
    for (final node in nodes) {
      canvas.drawCircle(
        node.center,
        node.radius,
        Paint()..color = colors[node.group.index],
      );
      if (node.id == selected) {
        canvas.drawCircle(
          node.center,
          node.radius + 5,
          Paint()
            ..color = selectedColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GraphPainter oldDelegate) =>
      oldDelegate.graph != graph ||
      oldDelegate.camera != camera ||
      oldDelegate.selected != selected ||
      oldDelegate.edgeColor != edgeColor ||
      oldDelegate.selectedColor != selectedColor ||
      oldDelegate.highContrast != highContrast ||
      !listEquals(oldDelegate.colors, colors);
}
