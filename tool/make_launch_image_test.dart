// Chụp robot đang ngủ làm ảnh mở app, để ảnh của máy khớp từng chấm với khung hình đầu của app.
// Chạy: flutter test tool/make_launch_image_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:amimate/core/widgets/robot_face.dart';
import 'package:amimate/features/splash/presentation/screens/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _ios = 'ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage';
const _android = 'android/app/src/main/res/drawable';
final _files = <double, List<String>>{
  1: ['$_ios.png', '$_android-mdpi/launch_robot.png'],
  1.5: ['$_android-hdpi/launch_robot.png'],
  2: ['$_ios@2x.png', '$_android-xhdpi/launch_robot.png'],
  3: ['$_ios@3x.png', '$_android-xxhdpi/launch_robot.png'],
  4: ['$_android-xxxhdpi/launch_robot.png'],
};

/// Android 12 trở lên đòi khung 288, chỉ hiện vòng tròn 192 ở giữa.
const _iconFrame = 288.0;

Future<ui.Image> _framed(ui.Image robot, double scale) {
  final side = _iconFrame * scale;
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawImage(
    robot,
    Offset((side - robot.width) / 2, (side - robot.height) / 2),
    Paint(),
  );
  return recorder.endRecording().toImage(side.round(), side.round());
}

Future<void> _save(ui.Image image, String path) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(data!.buffer.asUint8List());
}

void main() {
  testWidgets('make launch image', (tester) async {
    final face = RobotFaceController(mood: FaceMood.sleep);
    addTearDown(face.dispose);
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox.fromSize(
              size: SplashScreen.launchFaceSize,
              child: RobotFace(controller: face),
            ),
          ),
        ),
      ),
    );
    final box =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      for (final MapEntry(key: scale, value: paths) in _files.entries) {
        final image = await box.toImage(pixelRatio: scale);
        final icon = await _framed(image, scale);
        for (final path in paths) {
          await _save(image, path);
          if (path.startsWith(_android)) {
            await _save(icon, path.replaceAll('launch_robot', 'launch_icon'));
          }
        }
      }
    });
  });
}
