import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

typedef _Haptic = Future<void> Function();

/// Mỗi thao tác có một tiếng và một kiểu rung; thiếu phần nào là cố ý.
enum FeelEvent {
  tap('tap', HapticFeedback.lightImpact),
  toggle('toggle', HapticFeedback.selectionClick),
  swipe('swipe', HapticFeedback.selectionClick),
  pull('swipe', HapticFeedback.mediumImpact),
  hold('swipe', HapticFeedback.heavyImpact),
  light('light', HapticFeedback.mediumImpact),
  dark('dark', HapticFeedback.mediumImpact),
  wink('wink', HapticFeedback.lightImpact),
  happy('happy', HapticFeedback.lightImpact),
  love('love', HapticFeedback.mediumImpact),
  wow('wow', HapticFeedback.mediumImpact),
  sleepy('sleepy', HapticFeedback.lightImpact),
  success('success', HapticFeedback.successNotification),
  error('error', HapticFeedback.errorNotification),
  dust('dust', HapticFeedback.heavyImpact),
  digit1('digit1', HapticFeedback.selectionClick),
  digit2('digit2', HapticFeedback.selectionClick),
  digit3('digit3', HapticFeedback.selectionClick),
  digit4('digit4', HapticFeedback.selectionClick),
  digit5('digit5', HapticFeedback.selectionClick),
  digit6('digit6', HapticFeedback.selectionClick);

  const FeelEvent(this.sound, this._haptic);

  final String sound;
  final _Haptic _haptic;

  static const digits = [digit1, digit2, digit3, digit4, digit5, digit6];
}

abstract interface class FeelOutput {
  void sound(String name);

  void haptic(FeelEvent event);
}

/// Tiếng và rung của app. Là biến toàn cục vì cả hiệu ứng mực của nút cũng cần gọi, mà ở đó
/// không có context. Chưa gắn [output] thì im lặng, nên test không cần giả lập gì.
abstract final class Feel {
  static FeelOutput? output;
  static bool hasSound = true;
  static bool hasHaptics = true;

  static void play(FeelEvent event) {
    if (hasSound) output?.sound(event.sound);
    if (hasHaptics) output?.haptic(event);
  }
}

/// Phát qua mã gốc của máy: tôn trọng chế độ im lặng và không cắt nhạc đang nghe.
class DeviceFeelOutput implements FeelOutput {
  DeviceFeelOutput() {
    _send('load', {
      for (final name in {for (final event in FeelEvent.values) event.sound})
        name: 'assets/sounds/$name.wav',
    });
  }

  static const _channel = MethodChannel('amimate/sound');

  @override
  void sound(String name) => _send('play', name);

  @override
  void haptic(FeelEvent event) => unawaited(_ignoreErrors(event._haptic()));

  void _send(String method, Object argument) =>
      unawaited(_ignoreErrors(_channel.invokeMethod<void>(method, argument)));

  /// Không kêu, không rung được thì thôi, không được làm hỏng thao tác.
  static Future<void> _ignoreErrors(Future<void> call) async {
    try {
      await call;
    } on PlatformException catch (error) {
      debugPrint('Feel: ${error.message}');
    } on MissingPluginException {
      debugPrint('Feel: máy này không hỗ trợ');
    }
  }
}
