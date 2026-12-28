import 'dart:io';

import 'package:amimate/app.dart';
import 'package:amimate/core/feel/feel.dart';
import 'package:amimate/core/feel/feel_settings.dart';
import 'package:amimate/core/network/dio_provider.dart';
import 'package:amimate/core/router/app_router.dart';
import 'package:amimate/core/storage/token_storage.dart';
import 'package:amimate/core/theme/app_theme.dart';
import 'package:amimate/core/widgets/robot_face.dart';
import 'package:amimate/core/widgets/six_digit_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_test_helpers.dart';
import '../../support/fake_api.dart';
import '../../support/recording_feel.dart';

class _MemoryFeelStorage implements FeelSettingsStorage {
  FeelSettings? saved;

  @override
  Future<FeelSettings> read() async => saved ?? (sound: true, haptics: true);

  @override
  Future<void> write(FeelSettings settings) async => saved = settings;
}

void main() {
  Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: Center(child: child)),
    ),
  );

  test('every sound file exists', () {
    for (final event in FeelEvent.values) {
      expect(
        File('assets/sounds/${event.sound}.wav').existsSync(),
        isTrue,
        reason: event.sound,
      );
    }
  });

  testWidgets('every button ticks once, a disabled one stays silent', (
    tester,
  ) async {
    final feel = RecordingFeel();
    await show(
      tester,
      Column(
        children: [
          FilledButton(onPressed: () {}, child: const Text('Chính')),
          const FilledButton(onPressed: null, child: Text('Tắt')),
          TextButton(onPressed: () {}, child: const Text('Chữ')),
          IconButton(onPressed: () {}, icon: const Icon(Icons.add)),
          ListTile(onTap: () {}, title: const Text('Dòng')),
        ],
      ),
    );
    await tester.tap(find.text('Tắt'));
    expect(feel.sounds, isEmpty);
    for (final target in [
      find.text('Chính'),
      find.text('Chữ'),
      find.byIcon(Icons.add),
      find.text('Dòng'),
    ]) {
      feel.sounds.clear();
      feel.haptics.clear();
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(feel.sounds, ['tap'], reason: '$target');
      expect(feel.haptics, [FeelEvent.tap], reason: '$target');
    }
  });

  testWidgets('touching a button and sliding away is silent', (tester) async {
    final feel = RecordingFeel();
    await show(
      tester,
      FilledButton(onPressed: () {}, child: const Text('Chính')),
    );
    final finger = await tester.startGesture(
      tester.getCenter(find.text('Chính')),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await finger.moveBy(const Offset(0, 300));
    await finger.up();
    await tester.pumpAndSettle();
    expect(feel.sounds, isEmpty);
  });

  testWidgets('each digit plays a higher note, deleting is silent', (
    tester,
  ) async {
    final feel = RecordingFeel();
    final code = TextEditingController();
    addTearDown(code.dispose);
    await show(
      tester,
      SixDigitField(controller: code, label: 'Mã', validator: (_) => null),
    );
    final field = find.byType(TextFormField);
    await tester.enterText(field, '1');
    await tester.enterText(field, '12');
    await tester.enterText(field, '1');
    await tester.enterText(field, '123456');
    expect(feel.sounds, ['digit1', 'digit2', 'digit6']);

    code.clear();
    feel.sounds.clear();
    await tester.enterText(field, '7');
    expect(feel.sounds, ['digit1']);
  });

  testWidgets('the robot answers a touch and complains on failure', (
    tester,
  ) async {
    final feel = RecordingFeel();
    final face = RobotFaceController();
    addTearDown(face.dispose);
    await show(
      tester,
      SizedBox(width: 300, height: 180, child: RobotFace(controller: face)),
    );
    await tester.tap(find.byType(RobotFace));
    await tester.tap(find.byType(RobotFace));
    face.fail();
    expect(feel.sounds, ['wink', 'happy', 'error']);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('sound and vibration switch off separately and are remembered', (
    tester,
  ) async {
    final feel = RecordingFeel();
    final storage = _MemoryFeelStorage();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(
            MemoryTokenStorage(token: 'jwt'),
          ),
          dioProvider.overrideWithValue(FakeApi((_) => ok([])).dio),
          feelSettingsStorageProvider.overrideWithValue(storage),
        ],
        child: const AmiMateApp(),
      ),
    );
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.byType(AmiMateApp)))
        .read(appRouterProvider)
        .goNamed(AppRouteNames.settings);
    await tester.pumpAndSettle();

    await tapVisible(tester, find.byKey(const Key('settings-sound')));
    await tester.pumpAndSettle();
    expect(storage.saved, (sound: false, haptics: true));
    feel.sounds.clear();
    feel.haptics.clear();
    Feel.play(FeelEvent.tap);
    expect(feel.sounds, isEmpty);
    expect(feel.haptics, [FeelEvent.tap]);

    await tapVisible(tester, find.byKey(const Key('settings-haptics')));
    await tester.pumpAndSettle();
    expect(storage.saved, (sound: false, haptics: false));
    feel.haptics.clear();
    Feel.play(FeelEvent.tap);
    expect(feel.haptics, isEmpty);

    await tapVisible(tester, find.byKey(const Key('settings-sound')));
    await tester.pumpAndSettle();
    expect(feel.sounds, ['toggle']);
  });

  testWidgets('saved choice is applied when the app opens', (tester) async {
    final feel = RecordingFeel();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
          dioProvider.overrideWithValue(FakeApi((_) => ok([])).dio),
          initialFeelSettingsProvider.overrideWithValue((
            sound: false,
            haptics: false,
          )),
        ],
        child: const AmiMateApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
    expect(feel.sounds, isEmpty);
    expect(feel.haptics, isEmpty);
  });

  testWidgets('a phone that cannot play sound does not break the app', (
    tester,
  ) async {
    const channel = MethodChannel('amimate/sound');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (_) => throw PlatformException(code: 'loi'),
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    DeviceFeelOutput()
      ..sound('tap')
      ..haptic(FeelEvent.success);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
