import 'package:amimate/app.dart';
import 'package:amimate/core/network/dio_provider.dart';
import 'package:amimate/core/router/app_router.dart';
import 'package:amimate/core/storage/token_storage.dart';
import 'package:amimate/core/theme/theme_mode_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_test_helpers.dart';
import '../../support/fake_api.dart';

class _MemoryThemeStorage implements ThemeModeStorage {
  ThemeMode? saved;

  @override
  Future<ThemeMode> read() async => saved ?? ThemeMode.system;

  @override
  Future<void> write(ThemeMode mode) async => saved = mode;
}

void main() {
  late _MemoryThemeStorage storage;

  Future<void> openSettings(WidgetTester tester, ThemeMode initial) async {
    storage = _MemoryThemeStorage();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(
            MemoryTokenStorage(token: 'test-jwt'),
          ),
          dioProvider.overrideWithValue(FakeApi((_) => ok([])).dio),
          themeModeStorageProvider.overrideWithValue(storage),
          initialThemeModeProvider.overrideWithValue(initial),
        ],
        child: const AmiMateApp(),
      ),
    );
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.byType(AmiMateApp)))
        .read(appRouterProvider)
        .goNamed(AppRouteNames.settings);
    await tester.pumpAndSettle();
  }

  Brightness brightness(WidgetTester tester) =>
      Theme.of(tester.element(find.byKey(const Key('settings-sign-out'))))
          .brightness;

  testWidgets('choosing dark changes the app at once and is remembered', (
    tester,
  ) async {
    await openSettings(tester, ThemeMode.light);
    expect(brightness(tester), Brightness.light);

    await tester.tap(find.byKey(const Key('theme-dark')));
    await tester.pumpAndSettle();
    expect(brightness(tester), Brightness.dark);
    expect(storage.saved, ThemeMode.dark);

    await tester.tap(find.byKey(const Key('theme-light')));
    await tester.pumpAndSettle();
    expect(brightness(tester), Brightness.light);
    expect(storage.saved, ThemeMode.light);
  });

  testWidgets('system choice follows the phone', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await openSettings(tester, ThemeMode.system);
    expect(brightness(tester), Brightness.dark);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(brightness(tester), Brightness.light);
  });
}
