import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Vùng [area] tan thành các chấm bay đi, rồi gọi [onDone].
class DustBurst extends StatefulWidget {
  const DustBurst({super.key, required this.area, required this.onDone});

  final Rect area;
  final VoidCallback onDone;

  @override
  State<DustBurst> createState() => _DustBurstState();
}

class _DustBurstState extends State<DustBurst>
    with SingleTickerProviderStateMixin {
  static const _length = Duration(milliseconds: 1100);

  late final _time = AnimationController(vsync: this, duration: _length);
  late final List<_Speck> _specks;

  @override
  void initState() {
    super.initState();
    final random = math.Random();
    final area = widget.area;
    _specks = [
      for (var x = 6.0; x < area.width; x += 8)
        for (var y = 6.0; y < area.height; y += 8)
          _Speck(
            start: area.topLeft + Offset(x, y),
            delay: x / area.width * 340 + random.nextDouble() * 90,
            drift: Offset(
              30 + random.nextDouble() * 90,
              -20 - random.nextDouble() * 90,
            ),
            isRed: random.nextDouble() < 0.07,
          ),
    ];
    _time.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _DustPainter(
          _time,
          _specks,
          Theme.of(context).colorScheme.onSurface,
          _length.inMilliseconds,
        ),
      ),
    );
  }
}

class _Speck {
  const _Speck({
    required this.start,
    required this.delay,
    required this.drift,
    required this.isRed,
  });

  final Offset start;
  final double delay;
  final Offset drift;
  final bool isRed;
}

class _DustPainter extends CustomPainter {
  _DustPainter(this.time, this.specks, this.color, this.length)
    : super(repaint: time);

  final Animation<double> time;
  final List<_Speck> specks;
  final Color color;
  final int length;

  @override
  void paint(Canvas canvas, Size size) {
    final now = time.value * length;
    final paint = Paint();
    for (final speck in specks) {
      final progress = math.max(0.0, (now - speck.delay) / 620);
      if (progress >= 1) continue;
      paint.color = (speck.isRed ? AppTheme.accent : color).withValues(
        alpha: progress > 0 ? 1 - progress : math.min(1, now / 120),
      );
      canvas.drawCircle(
        speck.start +
            Offset(
              speck.drift.dx * progress,
              speck.drift.dy * progress * progress,
            ),
        2.3 * (1 - progress * 0.6),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DustPainter oldDelegate) =>
      oldDelegate.specks != specks || oldDelegate.color != color;
}
