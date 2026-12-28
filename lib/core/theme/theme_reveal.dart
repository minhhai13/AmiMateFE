import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Khi đổi sáng/tối, màu mới lan ra từ chỗ vừa chạm.
///
/// Chụp giao diện cũ, đổi màu ngay bên dưới, rồi khoét ảnh cũ bằng một vòng tròn lớn dần.
class ThemeReveal extends StatefulWidget {
  const ThemeReveal({super.key, required this.child});

  final Widget child;

  static ThemeRevealState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<ThemeRevealState>();

  @override
  State<ThemeReveal> createState() => ThemeRevealState();
}

class ThemeRevealState extends State<ThemeReveal>
    with SingleTickerProviderStateMixin {
  final _boundary = GlobalKey();
  late final _progress = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  ui.Image? _before;
  Offset _origin = Offset.zero;

  @override
  void dispose() {
    _progress.dispose();
    _before?.dispose();
    super.dispose();
  }

  void run(Offset origin, VoidCallback change) {
    if (MediaQuery.disableAnimationsOf(context)) return change();
    // Chỉ chụp được khi khung hình đã vẽ xong.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final boundary =
          _boundary.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = boundary.toImageSync(
        pixelRatio: MediaQuery.devicePixelRatioOf(context),
      );
      setState(() {
        _before?.dispose();
        _before = image;
        _origin = origin;
      });
      change();
      _progress.forward(from: 0).whenComplete(() {
        if (!mounted || _before != image) return;
        setState(() => _before = null);
        image.dispose();
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final before = _before;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(key: _boundary, child: widget.child),
        if (before != null)
          IgnorePointer(
            child: CustomPaint(
              painter: _RevealPainter(before, _origin, _progress),
            ),
          ),
      ],
    );
  }
}

class _RevealPainter extends CustomPainter {
  _RevealPainter(this.before, this.origin, this.progress)
    : super(repaint: progress);

  final ui.Image before;
  final Offset origin;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final radius =
        Curves.easeInOut.transform(progress.value) *
        (size.longestSide + size.shortestSide);
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addOval(Rect.fromCircle(center: origin, radius: radius)),
    );
    canvas.drawImageRect(
      before,
      Offset.zero & Size(before.width.toDouble(), before.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.low,
    );
  }

  @override
  bool shouldRepaint(_RevealPainter old) =>
      old.before != before || old.origin != origin;
}
