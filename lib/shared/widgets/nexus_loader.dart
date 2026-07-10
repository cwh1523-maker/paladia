import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';

enum NexusLoaderSize { sm, md, lg }

extension on NexusLoaderSize {
  double get side {
    return switch (this) {
      NexusLoaderSize.sm => 24,
      NexusLoaderSize.md => 36,
      NexusLoaderSize.lg => 48,
    };
  }
}

class NexusMorphLoader extends StatefulWidget {
  const NexusMorphLoader({
    super.key,
    this.size = NexusLoaderSize.md,
    this.color,
  });

  final NexusLoaderSize size;
  final Color? color;

  @override
  State<NexusMorphLoader> createState() => _NexusMorphLoaderState();
}

class _NexusMorphLoaderState extends State<NexusMorphLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final color = widget.color ?? tokens.textPrimary;
    final side = widget.size.side;

    return SizedBox.square(
      dimension: side,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return CustomPaint(
            painter: _MorphLoaderPainter(
              progress: _controller.value,
              color: color,
            ),
          );
        },
      ),
    );
  }
}

class NexusBoxLoader extends StatefulWidget {
  const NexusBoxLoader({
    super.key,
    this.size = NexusLoaderSize.md,
    this.color,
    this.shadowColor,
  });

  final NexusLoaderSize size;
  final Color? color;
  final Color? shadowColor;

  @override
  State<NexusBoxLoader> createState() => _NexusBoxLoaderState();
}

class _NexusBoxLoaderState extends State<NexusBoxLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final side = widget.size.side * 1.2;
    final color = widget.color ?? tokens.textPrimary;
    final shadowColor =
        widget.shadowColor ?? tokens.textPrimary.withValues(alpha: 0.18);

    return SizedBox.square(
      dimension: side,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return CustomPaint(
            painter: _BoxLoaderPainter(
              progress: _controller.value,
              color: color,
              shadowColor: shadowColor,
            ),
          );
        },
      ),
    );
  }
}

class _MorphLoaderPainter extends CustomPainter {
  const _MorphLoaderPainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  static const List<Offset> _anchors = [
    Offset(0, -1),
    Offset(1, 0),
    Offset(0, 1),
    Offset(-1, 0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final dotSide = size.shortestSide * 0.145;
    final radius = size.shortestSide * 0.275;
    final paint = Paint()..color = color;

    for (var index = 0; index < 4; index++) {
      final shifted = (progress + index * 0.1) % 1;
      final orbit = shifted * 4;
      final start = orbit.floor() % 4;
      final end = (start + 1) % 4;
      final localT = Curves.easeInOut.transform(orbit - orbit.floor());
      final anchor = Offset.lerp(_anchors[start], _anchors[end], localT)!;
      final pulse = 0.84 + math.sin((shifted * math.pi * 2) + index) * 0.16;
      final side = dotSide * pulse;
      final offset = center + anchor * radius;
      final rect = Rect.fromCenter(center: offset, width: side, height: side);

      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(side * 0.45)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MorphLoaderPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}

class _BoxLoaderPainter extends CustomPainter {
  const _BoxLoaderPainter({
    required this.progress,
    required this.color,
    required this.shadowColor,
  });

  final double progress;
  final Color color;
  final Color shadowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide * 0.19;
    final center = Offset(size.width / 2, size.height * 0.37);
    final phase = Curves.easeInOutCubic.transform(
      math.sin(progress * math.pi * 2) * 0.5 + 0.5,
    );
    final spread = unit * (0.35 + phase * 1.1);
    final lift = unit * (0.1 + (1 - phase) * 0.35);

    _drawShadow(canvas, center + Offset(0, unit * 2.45), unit, phase);
    _drawCube(canvas, center + Offset(-spread, lift), unit);
    _drawCube(canvas, center + Offset(spread, lift), unit);

    if (phase < 0.48) {
      final opacity = ((0.48 - phase) / 0.48).clamp(0.0, 1.0).toDouble();
      _drawCube(
        canvas,
        center + Offset(0, -unit * (0.62 - phase * 0.5)),
        unit,
        opacity: opacity,
      );
    }
  }

  void _drawShadow(Canvas canvas, Offset center, double unit, double phase) {
    final shadowPaint = Paint()..color = shadowColor;
    final spread = unit * (0.55 + phase * 0.95);
    final top = center + Offset(0, -unit * 0.2);
    final left = center + Offset(-spread, unit * 0.32);
    final bottom = center + Offset(0, unit * 0.85);
    final right = center + Offset(spread, unit * 0.32);

    canvas.drawPath(
      Path()
        ..moveTo(top.dx, top.dy)
        ..lineTo(right.dx, right.dy)
        ..lineTo(bottom.dx, bottom.dy)
        ..lineTo(left.dx, left.dy)
        ..close(),
      shadowPaint,
    );
  }

  void _drawCube(
    Canvas canvas,
    Offset center,
    double unit, {
    double opacity = 1,
  }) {
    final topPaint = Paint()..color = color.withValues(alpha: opacity);
    final leftPaint = Paint()
      ..color = Color.lerp(
        color,
        Colors.black,
        0.18,
      )!.withValues(alpha: opacity);
    final rightPaint = Paint()
      ..color = Color.lerp(
        color,
        Colors.black,
        0.32,
      )!.withValues(alpha: opacity);

    final top = center + Offset(0, -unit * 0.68);
    final left = center + Offset(-unit, -unit * 0.18);
    final right = center + Offset(unit, -unit * 0.18);
    final middle = center + Offset(0, unit * 0.34);
    final lowerLeft = center + Offset(-unit, unit * 0.88);
    final lowerRight = center + Offset(unit, unit * 0.88);
    final bottom = center + Offset(0, unit * 1.42);

    canvas.drawPath(
      Path()
        ..moveTo(top.dx, top.dy)
        ..lineTo(right.dx, right.dy)
        ..lineTo(middle.dx, middle.dy)
        ..lineTo(left.dx, left.dy)
        ..close(),
      topPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(left.dx, left.dy)
        ..lineTo(middle.dx, middle.dy)
        ..lineTo(bottom.dx, bottom.dy)
        ..lineTo(lowerLeft.dx, lowerLeft.dy)
        ..close(),
      leftPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(right.dx, right.dy)
        ..lineTo(lowerRight.dx, lowerRight.dy)
        ..lineTo(bottom.dx, bottom.dy)
        ..lineTo(middle.dx, middle.dy)
        ..close(),
      rightPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _BoxLoaderPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.shadowColor != shadowColor;
  }
}
