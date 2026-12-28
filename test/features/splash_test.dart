import 'dart:async';

import 'package:amimate/app.dart';
import 'package:amimate/core/storage/token_storage.dart';
import 'package:amimate/core/widgets/robot_face.dart';
import 'package:amimate/features/splash/presentation/screens/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _SlowStorage implements TokenStorage {
  Completer<String?> reading = Completer();

  @override
  Future<String?> readToken() => reading.future;

  @override
  Future<void> writeToken(String token) async {}

  @override
  Future<void> deleteToken() async {}
}

void main() {
  late _SlowStorage storage;

  Future<void> open(WidgetTester tester) {
    storage = _SlowStorage();
    return tester.pumpWidget(
      ProviderScope(
        overrides: [tokenStorageProvider.overrideWithValue(storage)],
        child: const AmiMateApp(),
      ),
    );
  }

  testWidgets('the first frame matches the launch image of the phone', (
    tester,
  ) async {
    await open(tester);
    final face = find.byType(RobotFace);
    expect(tester.widget<RobotFace>(face).controller.look, isNull);
    expect(tester.getSize(face), SplashScreen.launchFaceSize);
    expect(
      tester.getCenter(face),
      tester.view.physicalSize.center(Offset.zero) /
          tester.view.devicePixelRatio,
    );
    storage.reading.complete(null);
    await tester.pumpAndSettle();
  });

  testWidgets('the robot wakes, searches when slow, and never moves away', (
    tester,
  ) async {
    await open(tester);
    final face = find.byType(RobotFace);
    final center = tester.getCenter(face);
    final controller = tester.widget<RobotFace>(face).controller;
    expect(controller.mood, FaceMood.idle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.getSize(face), const Size(240, 140));
    expect(tester.getCenter(face), center);
    await tester.pump(const Duration(milliseconds: 500));
    expect(controller.mood, FaceMood.scan);

    storage.reading.completeError(StateError('hỏng'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.mood, FaceMood.error);
    expect(find.text('Thử lại'), findsOneWidget);

    storage.reading = Completer()..complete(null);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-submit')), findsOneWidget);
  });

  testWidgets('the wake-up is seen even when the session is read at once', (
    tester,
  ) async {
    await open(tester);
    storage.reading.complete(null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(tester.getSize(find.byType(RobotFace)), const Size(240, 140));

    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-submit')), findsOneWidget);
  });

  testWidgets('a keyboard left open by another app does not move the robot', (
    tester,
  ) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    addTearDown(tester.view.reset);
    await open(tester);
    expect(
      tester.getCenter(find.byType(RobotFace)),
      tester.view.physicalSize.center(Offset.zero) /
          tester.view.devicePixelRatio,
    );
    storage.reading.complete(null);
    await tester.pumpAndSettle();
  });
}
