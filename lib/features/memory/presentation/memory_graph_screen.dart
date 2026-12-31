import 'package:familiar/shared/presentation/familiar_icon.dart';

import '../../../shared/presentation/familiar_controls.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/familiar_editorial.dart';
import '../domain/memory.dart';
import 'memory_bloc.dart';
import 'memory_detail_screen.dart';
import 'memory_labels.dart';
import 'memory_navigation.dart';

void openKnowledgeGraph(BuildContext context) {
  context.read<MemoryBloc>().add(const MemoryGraphRequested());
  pushMemoryRoute(context, const KnowledgeGraphScreen());
}

enum GraphGestureMode { rotate, pan }

class KnowledgeGraphScreen extends StatefulWidget {
  const KnowledgeGraphScreen({super.key});
  @override
  State<KnowledgeGraphScreen> createState() => _KnowledgeGraphScreenState();
}

class _KnowledgeGraphScreenState extends State<KnowledgeGraphScreen> {
  bool _showTextList = false;
  GraphGestureMode _mode = GraphGestureMode.rotate;
  final _scroll = ScrollController();
  final _listAnchor = GlobalKey();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _toggleTextList() {
    setState(() => _showTextList = !_showTextList);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_showTextList) {
        final anchor = _listAnchor.currentContext;
        if (anchor != null) {
          Scrollable.ensureVisible(
            anchor,
            duration: Duration.zero,
            alignment: 0,
          );
        }
      } else if (_scroll.hasClients) {
        _scroll.jumpTo(0);
      }
    });
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<MemoryBloc, MemoryState>(
    builder: (context, state) {
      final graph = state.graph;
      final selected = state.selectedId == null
          ? null
          : state.details[state.selectedId];
      return GlassFeaturePage(
        title: graphHeading(context),
        editorialHeader: true,
        maxContentWidth: 720,
        controller: _scroll,
        trailing: graph == null
            ? null
            : Semantics(
                expanded: _showTextList,
                child: FamiliarIconButton(
                  key: const Key('memoryGraphListToggle'),
                  tooltip: _showTextList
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
                  icon: FamiliarIcon(
                    _showTextList
                        ? FamiliarGlyph.hubOutlined
                        : FamiliarGlyph.list,
                  ),
                  onPressed: _toggleTextList,
                ),
              ),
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
            FamiliarEditorialSurface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    memoryCounts(context, state.summary),
                    style: FamiliarEditorialType.section(context),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    memoryText(
                      context,
                      'Illustrative 3D layout; lines are explicit fixture relationships. Distance is not semantic similarity or BGE-M3 output.',
                      'Условная 3D-раскладка; линии — явные демо-связи. Расстояние не означает смысловое сходство или результат BGE-M3.',
                    ),
                    style: FamiliarEditorialType.secondary(context),
                  ),
                  const SizedBox(height: 12),
                  _GraphModeSelector(
                    mode: _mode,
                    onChanged: (mode) => setState(() => _mode = mode),
                  ),
                  const SizedBox(height: 8),
                  MemoryGraphCanvas(
                    graph: graph,
                    camera: state.camera,
                    selectedId: state.selectedId,
                    mode: _mode,
                    onCameraChanged: (camera) => context.read<MemoryBloc>().add(
                      MemoryCameraChanged(camera),
                    ),
                    onSelected: (id) =>
                        context.read<MemoryBloc>().add(MemoryNodeSelected(id)),
                  ),
                  const SizedBox(height: 8),
                  _GraphControls(
                    camera: state.camera,
                    mode: _mode,
                    selected: graph.nodes
                        .where((node) => node.id == state.selectedId)
                        .firstOrNull,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    memoryText(
                      context,
                      'Drag in the selected mode. Two fingers pan and pinch; scroll to zoom. Tap a node to select. Text list in the header.',
                      'Перетаскивай в выбранном режиме. Два пальца — сдвиг и масштаб. Колесо — масштаб, нажатие — выбор узла. Список — вверху.',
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
              FamiliarEditorialSurface(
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
            if (_showTextList) ...[
              const SizedBox(height: 8),
              FamiliarEditorialSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      memoryText(
                        context,
                        'Textual node list',
                        'Текстовый список узлов',
                      ),
                      key: _listAnchor,
                      style: FamiliarEditorialType.section(context),
                    ),
                    const SizedBox(height: 8),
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
                        trailing: state.selectedId == node.id
                            ? const FamiliarIcon(FamiliarGlyph.check, size: 18)
                            : null,
                        onTap: () => context.read<MemoryBloc>().add(
                          MemoryNodeSelected(node.id),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ],
      );
    },
  );
}

class _GraphModeSelector extends StatelessWidget {
  const _GraphModeSelector({required this.mode, required this.onChanged});
  final GraphGestureMode mode;
  final ValueChanged<GraphGestureMode> onChanged;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact =
          constraints.maxWidth < 300 ||
          MediaQuery.textScalerOf(context).scale(14) > 18;
      final choices = [
        FamiliarEditorialChoice(
          key: const Key('graphModeRotate'),
          label: memoryText(context, 'Rotate', 'Вращение'),
          selected: mode == GraphGestureMode.rotate,
          onSelected: (_) => onChanged(GraphGestureMode.rotate),
        ),
        FamiliarEditorialChoice(
          key: const Key('graphModePan'),
          label: memoryText(context, 'Pan', 'Перемещение'),
          selected: mode == GraphGestureMode.pan,
          onSelected: (_) => onChanged(GraphGestureMode.pan),
        ),
      ];
      return compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [choices[0], const SizedBox(height: 4), choices[1]],
            )
          : Row(
              children: [
                Expanded(child: choices[0]),
                const SizedBox(width: 8),
                Expanded(child: choices[1]),
              ],
            );
    },
  );
}

class _GraphControls extends StatelessWidget {
  const _GraphControls({
    required this.camera,
    required this.mode,
    this.selected,
  });
  final GraphCamera camera;
  final GraphGestureMode mode;
  final MemoryNode? selected;
  @override
  Widget build(BuildContext context) {
    final bloc = context.read<MemoryBloc>();
    void change(GraphCamera next) => bloc.add(MemoryCameraChanged(next));
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (mode == GraphGestureMode.rotate) ...[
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
        ] else ...[
          FamiliarIconButton(
            key: const Key('graphPanLeft'),
            tooltip: memoryText(context, 'Pan left', 'Сдвинуть влево'),
            onPressed: camera.panX <= -camera.panLimit
                ? null
                : () => change(camera.panBy(-.25, 0)),
            icon: const FamiliarIcon(FamiliarGlyph.arrowBackIosNew),
          ),
          FamiliarIconButton(
            key: const Key('graphPanRight'),
            tooltip: memoryText(context, 'Pan right', 'Сдвинуть вправо'),
            onPressed: camera.panX >= camera.panLimit
                ? null
                : () => change(camera.panBy(.25, 0)),
            icon: const FamiliarIcon(FamiliarGlyph.chevronRight),
          ),
          FamiliarIconButton(
            key: const Key('graphPanUp'),
            tooltip: memoryText(context, 'Pan up', 'Сдвинуть вверх'),
            onPressed: camera.panY <= -camera.panLimit
                ? null
                : () => change(camera.panBy(0, -.25)),
            icon: const FamiliarIcon(FamiliarGlyph.keyboardArrowUp),
          ),
          FamiliarIconButton(
            key: const Key('graphPanDown'),
            tooltip: memoryText(context, 'Pan down', 'Сдвинуть вниз'),
            onPressed: camera.panY >= camera.panLimit
                ? null
                : () => change(camera.panBy(0, .25)),
            icon: const FamiliarIcon(FamiliarGlyph.keyboardArrowDown),
          ),
        ],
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
          key: const Key('graphCenterSelected'),
          tooltip: memoryText(
            context,
            'Center selected fact',
            'Центрировать выбранный факт',
          ),
          onPressed: selected == null
              ? null
              : () => change(camera.centerOn(selected!.position)),
          icon: const FamiliarIcon(FamiliarGlyph.centerFocusStrong),
        ),
        FamiliarIconButton(
          key: const Key('graphReset'),
          tooltip: memoryText(context, 'Reset view', 'Сбросить вид'),
          onPressed: () => change(const GraphCamera()),
          icon: const FamiliarIcon(FamiliarGlyph.refresh),
        ),
        Text(
          '${(camera.zoom * 100).round()}%',
          key: const Key('graphZoomValue'),
          style: FamiliarEditorialType.meta(context),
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
  final center = Offset(
    size.width / 2 + camera.panX * scale,
    size.height / 2 + camera.panY * scale,
  );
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
    this.mode = GraphGestureMode.rotate,
    super.key,
  });
  final MemoryGraph graph;
  final GraphCamera camera;
  final String? selectedId;
  final ValueChanged<GraphCamera> onCameraChanged;
  final ValueChanged<String> onSelected;
  final GraphGestureMode mode;
  @override
  State<MemoryGraphCanvas> createState() => _MemoryGraphCanvasState();
}

class _MemoryGraphCanvasState extends State<MemoryGraphCanvas> {
  late GraphCamera _camera;
  final _focus = FocusNode(debugLabel: 'knowledge graph');
  final _pointers = <int, Offset>{};
  Offset? _tapStart;
  bool _moved = false, _multiSeen = false, _cancelled = false;
  double _trackpadScale = 1;
  bool _focused = false;
  @override
  void initState() {
    super.initState();
    _camera = widget.camera;
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MemoryGraphCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.camera != widget.camera) _camera = widget.camera;
  }

  void _commit(GraphCamera next) {
    if (!mounted) return;
    if (next != _camera) setState(() => _camera = next);
    widget.onCameraChanged(next);
  }

  GraphCamera _move(double dx, double dy) => widget.mode == GraphGestureMode.pan
      ? _camera.panBy(dx, dy)
      : _camera.rotate(dx, dy);
  KeyEventResult _key(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    GraphCamera? next;
    if (key == LogicalKeyboardKey.arrowLeft) {
      next = _move(-.2, 0);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      next = _move(.2, 0);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      next = _move(0, -.2);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      next = _move(0, .2);
    } else if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.numpadAdd) {
      next = _camera.withZoom(_camera.zoom + .2);
    } else if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      next = _camera.withZoom(_camera.zoom - .2);
    } else if (key == LogicalKeyboardKey.home) {
      next = const GraphCamera();
    } else if (key == LogicalKeyboardKey.keyF) {
      final node = widget.graph.nodes
          .where((node) => node.id == widget.selectedId)
          .firstOrNull;
      if (node != null) next = _camera.centerOn(node.position);
    }
    if (next == null) return KeyEventResult.ignored;
    _commit(next);
    return KeyEventResult.handled;
  }

  // The graph is a self-contained viewport. Claim pointers within its bounds
  // so a vertical two-finger pan cannot be stolen by the parent ListView.
  // The surrounding page still scrolls normally outside the canvas. Track at
  // most two pointers; never turn a drag, cancellation or multi-touch into tap.
  void _down(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryButton) {
      return;
    }
    if (_pointers.isEmpty) {
      _tapStart = event.localPosition;
      _moved = false;
      _multiSeen = false;
      _cancelled = false;
      _focus.requestFocus();
    }
    if (_pointers.length >= 2) {
      _multiSeen = true;
      return;
    }
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.length > 1) {
      _multiSeen = true;
      _moved = true;
    }
  }

  void _pointerMove(PointerMoveEvent event, Size size) {
    final old = _pointers[event.pointer];
    if (old == null) return;
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryButton) {
      _finish(event.pointer, event.localPosition, size, cancelled: true);
      return;
    }
    final scale = math.min(size.width, size.height) * .40;
    if (!scale.isFinite || scale <= 0) return;
    final position = event.localPosition;
    if (!position.dx.isFinite || !position.dy.isFinite) return;
    final before = _pointers.values.toList();
    _pointers[event.pointer] = position;
    GraphCamera next = _camera;
    if (_pointers.length == 2) {
      final after = _pointers.values.toList();
      final oldCenter = (before[0] + before[1]) / 2,
          newCenter = (after[0] + after[1]) / 2;
      final oldSpan = (before[0] - before[1]).distance,
          newSpan = (after[0] - after[1]).distance;
      final anchor = oldCenter - Offset(size.width / 2, size.height / 2);
      if (oldSpan > 1 && newSpan > 1) {
        next = next.zoomAt(
          next.zoom * newSpan / oldSpan,
          anchor.dx / scale,
          anchor.dy / scale,
        );
      }
      final delta = newCenter - oldCenter;
      next = next.panBy(delta.dx / scale, delta.dy / scale);
    } else {
      var delta = position - old;
      if (!_moved) {
        final start = _tapStart ?? old;
        if ((position - start).distance <= kTouchSlop) return;
        _moved = true;
        delta = position - start;
      }
      // Once a pinch begins, lifting one finger must not unexpectedly rotate.
      if (widget.mode == GraphGestureMode.pan || _multiSeen) {
        next = next.panBy(delta.dx / scale, delta.dy / scale);
      } else {
        next = next.rotate(delta.dx * .012, delta.dy * .012);
      }
    }
    if (next != _camera) setState(() => _camera = next);
  }

  void _finish(
    int pointer,
    Offset position,
    Size size, {
    bool cancelled = false,
  }) {
    if (_pointers.remove(pointer) == null) return;
    _cancelled |= cancelled;
    if (_pointers.isNotEmpty) return;
    final tap =
        !_moved &&
        !_multiSeen &&
        !_cancelled &&
        _tapStart != null &&
        (position - _tapStart!).distance <= kTouchSlop;
    if (tap) {
      final id = graphHitTest(
        projectGraph(widget.graph, _camera, size),
        position,
      );
      if (id != null) widget.onSelected(id);
    }
    _tapStart = null;
    _commit(_camera);
  }

  void _trackpadUpdate(PointerPanZoomUpdateEvent event, Size size) {
    final scale = math.min(size.width, size.height) * .40;
    if (!scale.isFinite ||
        scale <= 0 ||
        !event.scale.isFinite ||
        event.scale <= 0) {
      return;
    }
    final delta = event.panDelta;
    final anchor =
        event.localPosition - Offset(size.width / 2, size.height / 2);
    final ratio = event.scale / _trackpadScale;
    _trackpadScale = event.scale;
    final next = _camera
        .zoomAt(_camera.zoom * ratio, anchor.dx / scale, anchor.dy / scale)
        .panBy(delta.dx / scale, delta.dy / scale);
    if (next != _camera) setState(() => _camera = next);
  }

  void _wheel(PointerSignalEvent event, Size size) {
    if (event is! PointerScrollEvent ||
        !event.scrollDelta.dy.isFinite ||
        event.scrollDelta.dy == 0) {
      return;
    }
    final scale = math.min(size.width, size.height) * .40;
    if (!scale.isFinite || scale <= 0) return;
    final anchor =
        event.localPosition - Offset(size.width / 2, size.height / 2);
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      final factor = math.exp(-event.scrollDelta.dy.clamp(-300, 300) * .003);
      _commit(
        _camera.zoomAt(
          _camera.zoom * factor,
          anchor.dx / scale,
          anchor.dy / scale,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final preferredHeight = constraints.maxWidth >= 560 ? 360.0 : 300.0;
      // Leave space outside the gesture viewport even on a short display so
      // the surrounding page remains finger-scrollable.
      final height = math.min(
        preferredHeight,
        math.max(140.0, MediaQuery.sizeOf(context).height * .55),
      );
      final size = Size(constraints.maxWidth, height);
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
          'Arrow keys move in the selected mode; plus/minus zoom, F centers the selected fact, Home resets. A textual node list is also available.',
          'Стрелки управляют выбранным режимом; плюс/минус — масштаб, F — выбранный факт в центре, Home — сброс. Доступен текстовый список узлов.',
        ),
        child: Focus(
          key: const Key('graphKeyboardFocus'),
          focusNode: _focus,
          onKeyEvent: _key,
          onFocusChange: (focused) {
            if (mounted && focused != _focused) {
              setState(() => _focused = focused);
            }
          },
          child: Container(
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color:
                    _focused &&
                        FocusManager.instance.highlightMode ==
                            FocusHighlightMode.traditional
                    ? FamiliarEditorialTheme.of(context).accent
                    : Colors.transparent,
                width: 2,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: ColoredBox(
                color: scheme.surface.withValues(alpha: .65),
                child: RawGestureDetector(
                  key: const Key('memoryGraphCanvas'),
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  gestures: {
                    EagerGestureRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                          EagerGestureRecognizer
                        >(EagerGestureRecognizer.new, (_) {}),
                  },
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _down,
                    onPointerMove: (event) => _pointerMove(event, size),
                    onPointerUp: (event) =>
                        _finish(event.pointer, event.localPosition, size),
                    onPointerCancel: (event) => _finish(
                      event.pointer,
                      event.localPosition,
                      size,
                      cancelled: true,
                    ),
                    onPointerSignal: (event) => _wheel(event, size),
                    onPointerPanZoomStart: (_) {
                      _trackpadScale = 1;
                      _focus.requestFocus();
                    },
                    onPointerPanZoomUpdate: (event) =>
                        _trackpadUpdate(event, size),
                    onPointerPanZoomEnd: (_) => _commit(_camera),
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
