import 'package:flutter/material.dart';

import 'feel.dart';

/// Gợn mực kêu "tích" khi một lần chạm được nhận, nên mọi nút của app đều có tiếng và rung mà
/// không phải gắn từng nút. Nút đang tắt, hoặc chạm rồi kéo đi, thì không kêu.
class FeelSplashFactory extends InteractiveInkFeatureFactory {
  const FeelSplashFactory();

  @override
  InteractiveInkFeature create({
    required MaterialInkController controller,
    required RenderBox referenceBox,
    required Offset position,
    required Color color,
    required TextDirection textDirection,
    bool containedInkWell = false,
    RectCallback? rectCallback,
    BorderRadius? borderRadius,
    ShapeBorder? customBorder,
    double? radius,
    VoidCallback? onRemoved,
  }) => _FeelRipple(
    controller: controller,
    referenceBox: referenceBox,
    position: position,
    color: color,
    textDirection: textDirection,
    containedInkWell: containedInkWell,
    rectCallback: rectCallback,
    borderRadius: borderRadius,
    customBorder: customBorder,
    radius: radius,
    onRemoved: onRemoved,
  );
}

class _FeelRipple extends InkRipple {
  _FeelRipple({
    required super.controller,
    required super.referenceBox,
    required super.position,
    required super.color,
    required super.textDirection,
    super.containedInkWell,
    super.rectCallback,
    super.borderRadius,
    super.customBorder,
    super.radius,
    super.onRemoved,
  });

  @override
  void confirm() {
    Feel.play(FeelEvent.tap);
    super.confirm();
  }
}
