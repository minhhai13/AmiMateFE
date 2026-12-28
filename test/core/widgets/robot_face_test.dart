import 'package:amimate/core/widgets/robot_face.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late RobotFaceController face;

  setUp(() => face = RobotFaceController());
  tearDown(() => face.dispose());

  Future<void> show(WidgetTester tester, {bool reduceMotion = false}) =>
      tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduceMotion),
            child: Center(
              child: SizedBox(
                width: 358,
                height: 194,
                child: RobotFace(controller: face),
              ),
            ),
          ),
        ),
      );

  testWidgets('a passing mood gives way to busy, then the field, then rest', (
    tester,
  ) async {
    final field = Object();
    face.focus(field, FaceMood.shut);
    face.isBusy = true;
    face.flash(FaceMood.love, const Duration(seconds: 1));
    expect(face.mood, FaceMood.love);

    await tester.pump(const Duration(seconds: 1));
    expect(face.mood, FaceMood.scan);
    face.isBusy = false;
    expect(face.mood, FaceMood.shut);
    face.blur(field);
    expect(face.mood, FaceMood.idle);
  });

  test('leaving the old field does not undo the new one', () {
    final password = Object();
    final again = Object();
    face.focus(password, FaceMood.shut);
    face.focus(again, FaceMood.peek);
    face.blur(password);
    expect(face.mood, FaceMood.peek);
  });

  testWidgets('stops drawing when nothing moves', (tester) async {
    await show(tester);
    face.flash(FaceMood.happy, const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('tapping changes the expression, then it returns', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(find.byType(RobotFace));
    expect(face.mood, FaceMood.wink);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(face.mood, FaceMood.idle);
    await tester.pumpAndSettle();
  });

  testWidgets('searching does not animate when motion is reduced', (
    tester,
  ) async {
    await show(tester, reduceMotion: true);
    face.isBusy = true;
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
