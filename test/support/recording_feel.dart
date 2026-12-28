import 'package:amimate/core/feel/feel.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ghi lại tiếng và rung thay vì phát ra, tự gỡ sau mỗi test.
class RecordingFeel implements FeelOutput {
  RecordingFeel() {
    Feel.output = this;
    addTearDown(() {
      Feel.output = null;
      Feel.hasSound = Feel.hasHaptics = true;
    });
  }

  final sounds = <String>[];
  final haptics = <FeelEvent>[];

  @override
  void sound(String name) => sounds.add(name);

  @override
  void haptic(FeelEvent event) => haptics.add(event);
}
