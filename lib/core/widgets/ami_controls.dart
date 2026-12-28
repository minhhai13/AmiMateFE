import 'package:flutter/material.dart';

import 'robot_face.dart';

/// Nền chấm mờ của mọi trang.
class DotBackground extends StatelessWidget {
  const DotBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: _DotGridPainter(theme.colorScheme.surfaceDim),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _DotGridPainter extends CustomPainter {
  const _DotGridPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const step = 14.0;
    final end = size.height * 0.62;
    final paint = Paint();
    for (var y = step / 2; y < end; y += step) {
      paint.color = color.withValues(alpha: 0.75 * (1 - y / end));
      for (var x = step / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotGridPainter oldDelegate) => oldDelegate.color != color;
}

/// Trang có nền chấm và thanh tiêu đề trong suốt.
class AmiPage extends StatelessWidget {
  const AmiPage({
    super.key,
    this.title,
    this.leadingFace,
    this.actions,
    this.scrollsUnderBottom = false,
    required this.body,
  });

  final String? title;

  /// Khuôn mặt nhỏ đứng cạnh tiêu đề.
  final Widget? leadingFace;
  final List<Widget>? actions;

  /// Danh sách chạy tới sát mép dưới; trang tự chừa chỗ cho thanh vuốt của máy.
  final bool scrollsUnderBottom;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    return DotBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          toolbarHeight: title == null ? 0 : null,
          title: title == null
              ? null
              : Row(
                  children: [
                    if (leadingFace != null) ...[
                      leadingFace!,
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Text(title, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
          actions: actions,
        ),
        body: SafeArea(top: false, bottom: !scrollsUnderBottom, child: body),
      ),
    );
  }
}

/// Thu nhỏ một chút khi nhấn giữ.
class PressScale extends StatefulWidget {
  const PressScale({super.key, this.scale = 0.965, required this.child});

  final double scale;
  final Widget child;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _isDown = false;

  void _set(bool value) {
    if (_isDown != value) setState(() => _isDown = value);
  }

  @override
  Widget build(BuildContext context) {
    final isStill = MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _isDown && !isStill ? widget.scale : 1,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Nút chính: nền đậm, ô biểu tượng bên phải; khi chờ thì ba chấm nhấp nhô.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.arrow_forward_rounded,
    this.isBusy = false,
  });

  final String label;
  final IconData icon;
  final bool isBusy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PressScale(
      child: FilledButton(
        onPressed: isBusy ? null : onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(60),
          padding: const EdgeInsets.fromLTRB(22, 8, 8, 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          disabledBackgroundColor: isBusy ? colors.primary : null,
          disabledForegroundColor: isBusy ? colors.onPrimary : null,
        ),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            const SizedBox(width: 12),
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.onPrimary,
                borderRadius: BorderRadius.circular(14),
              ),
              child: isBusy
                  ? const DotsLoader()
                  : Icon(icon, size: 21, color: colors.primary),
            ),
          ],
        ),
      ),
    );
  }
}

class DotsLoader extends StatefulWidget {
  const DotsLoader({super.key});

  @override
  State<DotsLoader> createState() => _DotsLoaderState();
}

class _DotsLoaderState extends State<DotsLoader>
    with SingleTickerProviderStateMixin {
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Semantics(
      label: 'Đang xử lý',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            FadeTransition(
              opacity: _wave.drive(
                TweenSequence([
                  TweenSequenceItem(
                    tween: Tween(begin: 0.25, end: 1.0),
                    weight: 1,
                  ),
                  TweenSequenceItem(
                    tween: Tween(begin: 1.0, end: 0.25),
                    weight: 1,
                  ),
                ]).chain(_Shifted(i / 3)),
              ),
              child: Container(
                width: 5,
                height: 5,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ),
        ],
      ),
    );
  }
}

class _Shifted extends Animatable<double> {
  const _Shifted(this.by);

  final double by;

  @override
  double transform(double t) => (t + 1 - by) % 1;
}

/// Rung nhẹ mỗi khi [RobotFaceController.fail] được gọi.
class ShakeOnFail extends StatefulWidget {
  const ShakeOnFail({super.key, required this.controller, required this.child});

  final RobotFaceController controller;
  final Widget child;

  @override
  State<ShakeOnFail> createState() => _ShakeOnFailState();
}

class _ShakeOnFailState extends State<ShakeOnFail>
    with SingleTickerProviderStateMixin {
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final _offset = TweenSequence<Offset>([
    for (final (from, to) in const [(0, -9), (-9, 8), (8, -5), (-5, 3), (3, 0)])
      TweenSequenceItem(
        tween: Tween(
          begin: Offset(from.toDouble(), 0),
          end: Offset(to.toDouble(), 0),
        ),
        weight: 1,
      ),
  ]).animate(_shake);
  late int _seen = widget.controller.failures;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_check);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_check);
    _shake.dispose();
    super.dispose();
  }

  void _check() {
    if (_seen == widget.controller.failures) return;
    _seen = widget.controller.failures;
    if (!MediaQuery.disableAnimationsOf(context)) _shake.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _offset,
      builder: (_, child) =>
          Transform.translate(offset: _offset.value, child: child),
      child: widget.child,
    );
  }
}

extension FaceFormValidation on GlobalKey<FormState> {
  /// Kiểm tra các ô; nếu sai thì robot cũng báo.
  bool validateWithFace() {
    if (currentState!.validate()) return true;
    RobotFaceScope.maybeOf(currentContext!)?.fail();
    return false;
  }
}

/// Hình chấm riêng của mỗi đoạn chat, đối xứng hai bên, luôn giống nhau với cùng một mã.
class DotGlyph extends StatelessWidget {
  const DotGlyph(this.seed, {super.key, this.size = 46});

  final int seed;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: _GlyphPainter(seed)),
  );
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.seed);

  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(size.width * 0.3),
      ),
      Paint()..color = const Color(0xFF0B0B0C),
    );
    final step = size.width * 0.65 / 5;
    final start = (size.width - step * 4) / 2;
    final on = Paint()..color = Colors.white;
    final off = Paint()..color = const Color(0xFF3A3B40);
    var next = (seed * 7919) & 0x7fffffff;
    for (var y = 0; y < 5; y++) {
      for (var x = 0; x < 3; x++) {
        next = (next * 1103515245 + 12345) & 0x7fffffff;
        final isOn = (next >> 9) % 100 < 56;
        for (final column in {x, 4 - x}) {
          canvas.drawCircle(
            Offset(start + column * step, start + y * step),
            step * (isOn ? 0.41 : 0.2),
            isOn ? on : off,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) => oldDelegate.seed != seed;
}
