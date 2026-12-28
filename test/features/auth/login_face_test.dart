import 'package:amimate/app.dart';
import 'package:amimate/core/network/dio_provider.dart';
import 'package:amimate/core/storage/token_storage.dart';
import 'package:amimate/core/widgets/robot_face.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_test_helpers.dart';
import '../../support/fake_api.dart';

void main() {
  testWidgets('the robot looks away from the password and peeks when shown', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
          dioProvider.overrideWithValue(
            FakeApi((_) => failure(401, 'Email hoặc mật khẩu không đúng')).dio,
          ),
        ],
        child: const AmiMateApp(),
      ),
    );
    await tester.pumpAndSettle();
    final face = tester.widget<RobotFace>(find.byType(RobotFace)).controller;

    await tester.enterText(find.byKey(const Key('login-email')), 'a@b.vn');
    await tester.pumpAndSettle();
    expect(face.look, isNotNull);

    await tester.enterText(find.byKey(const Key('login-password')), 'sai');
    await tester.pumpAndSettle();
    expect(face.mood, FaceMood.shut);

    await tester.tap(find.byTooltip('Hiện mật khẩu'));
    await tester.pumpAndSettle();
    expect(face.mood, FaceMood.peek);

    await tapVisible(tester, find.byKey(const Key('login-submit')));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('Email hoặc mật khẩu không đúng'), findsOneWidget);
    expect(face.mood, FaceMood.error);
    await tester.pumpAndSettle();
  });
}
