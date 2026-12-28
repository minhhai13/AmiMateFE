import 'package:amimate/app.dart';
import 'package:amimate/core/network/dio_provider.dart';
import 'package:amimate/core/router/app_router.dart';
import 'package:amimate/core/storage/token_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/auth_test_helpers.dart';
import '../support/fake_api.dart';

const _robot = {
  'deviceId': '24',
  'name': 'Robot có cái tên thật dài ở phòng khách tầng hai',
  'createdAt': '2026-10-13T09:00:00.000Z',
};

void main() {
  Future<void> open(
    WidgetTester tester,
    String path, {
    required Size size,
    double textScale = 1,
    double keyboard = 0,
    bool signedIn = true,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size
      ..viewInsets = FakeViewPadding(bottom: keyboard);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final api = FakeApi((r) {
      if (r.path == 'devices') {
        return ok([
          _robot,
          {..._robot, 'deviceId': '25'},
        ]);
      }
      if (r.path.endsWith('messages')) {
        return ok({'items': [], 'hasMore': false});
      }
      final page = [
        for (var id = 9; id > 0; id--) chatJson(id, title: 'Tiêu đề dài ' * 5),
      ];
      return ok(
        r.method == 'POST' ? syncJson('COOLDOWN', chats: page) : pageJson(page),
      );
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(
            MemoryTokenStorage(token: signedIn ? 'jwt' : null),
          ),
          dioProvider.overrideWithValue(api.dio),
        ],
        child: const AmiMateApp(),
      ),
    );
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.byType(AmiMateApp)))
        .read(appRouterProvider)
        .go(path);
    await tester.pumpAndSettle();
  }

  for (final (path, signedIn) in [
    ('/login', false),
    ('/register', false),
    ('/forgot-password', false),
    ('/dashboard', true),
    ('/devices/claim', true),
    ('/devices/24/logs', true),
    ('/devices/24/logs/1', true),
    ('/settings', true),
    ('/settings/password', true),
  ]) {
    testWidgets('$path fits a small phone with large text', (tester) async {
      const size = Size(320, 568);
      await open(tester, path, size: size, textScale: 1.6, signedIn: signedIn);
      expect(tester.takeException(), isNull);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the keyboard does not hide the button under the PIN', (
    tester,
  ) async {
    await open(
      tester,
      '/devices/claim',
      size: const Size(393, 852),
      keyboard: 300,
    );
    await tester.showKeyboard(find.byKey(const Key('claim-pin-code')));
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.byKey(const Key('claim-submit'))).dy,
      lessThanOrEqualTo(552),
    );
  });
}
