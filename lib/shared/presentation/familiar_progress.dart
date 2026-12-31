import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Familiar-owned track and fill. No Material progress indicator rendering.
class FamiliarLinearProgress extends StatefulWidget {
  const FamiliarLinearProgress({
    this.value,
    this.semanticsLabel,
    this.semanticsValue,
    this.borderRadius,
    this.minHeight = 4,
    super.key,
  });
  final double? value;
  final String? semanticsLabel, semanticsValue;
  final BorderRadiusGeometry? borderRadius;
  final double minHeight;
  @override
  State<FamiliarLinearProgress> createState() => _FamiliarLinearProgressState();
}

class _FamiliarLinearProgressState extends State<FamiliarLinearProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant FamiliarLinearProgress old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.value == null &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled) {
      if (!_anim.isAnimating) {
        _anim.repeat();
      }
    } else {
      _anim.stop();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final v = widget.value?.clamp(0, 1).toDouble();
    return Semantics(
      label:
          widget.semanticsLabel ??
          (Localizations.localeOf(context).languageCode == 'ru'
              ? 'Загрузка'
              : 'Loading'),
      value:
          widget.semanticsValue ?? (v == null ? null : '${(100 * v).round()}%'),
      child: ClipRRect(
        borderRadius: widget.borderRadius ?? BorderRadius.circular(8),
        child: SizedBox(
          height: widget.minHeight,
          child: LayoutBuilder(
            builder: (context, c) => ColoredBox(
              color: scheme.secondaryContainer,
              child: AnimatedBuilder(
                animation: _anim,
                builder: (context, _) => Stack(
                  children: [
                    Positioned(
                      left: v == null
                          ? (c.maxWidth *
                                    (_anim.isAnimating
                                        ? _anim.value * .85 - .15
                                        : .28))
                                .clamp(0.0, c.maxWidth)
                          : 0,
                      top: 0,
                      bottom: 0,
                      width: c.maxWidth * (v ?? .28),
                      child: ColoredBox(color: scheme.primary),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FamiliarCircularProgress extends StatefulWidget {
  const FamiliarCircularProgress({super.key});
  @override
  State<FamiliarCircularProgress> createState() =>
      _FamiliarCircularProgressState();
}

class _FamiliarCircularProgressState extends State<FamiliarCircularProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled) {
      if (!_anim.isAnimating) {
        _anim.repeat();
      }
    } else {
      _anim.stop();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: Localizations.localeOf(context).languageCode == 'ru'
          ? 'Загрузка'
          : 'Loading',
      child: SizedBox.square(
        dimension: 32,
        child: AnimatedBuilder(
          animation: _anim,
          builder: (context, _) => CustomPaint(
            painter: _RingPainter(
              scheme.secondaryContainer,
              scheme.primary,
              _anim.value,
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.track, this.fill, this.progress);
  final Color track, fill;
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(3);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(rect, p..color = track);
    canvas.drawArc(
      rect,
      -math.pi / 2 + progress * 2 * math.pi,
      math.pi * .8,
      false,
      p..color = fill,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.progress != progress || old.track != track || old.fill != fill;
}
