import 'package:amimate/app.dart';
import 'package:amimate/core/network/dio_provider.dart';
import 'package:amimate/core/storage/token_storage.dart';
import 'package:amimate/core/widgets/robot_face.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_test_helpers.dart';
import '../../support/fake_api.dart';

Map<String, Object?> _robot(String id, String name) => {
  'deviceId': id,
  'name': name,
  'createdAt': '2026-10-13T09:00:00.000Z',
};

void main() {
  late List<Map<String, Object?>> robots;
  late FakeApi api;

  Future<void> open(WidgetTester tester) async {
    api = FakeApi((r) {
      if (r.path == 'devices/claim') {
        robots = [...robots, _robot('3', 'Robot mới')];
        return ok(robots.last);
      }
      return ok(robots);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(
            MemoryTokenStorage(token: 'test-jwt'),
          ),
          dioProvider.overrideWithValue(api.dio),
        ],
        child: const AmiMateApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() => robots = [_robot('1', 'Phòng khách'), _robot('2', 'Phòng ngủ')]);

  testWidgets('swiping goes through every robot and wraps around', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Phòng khách'), findsOneWidget);
    expect(find.text('Phòng ngủ'), findsNothing);

    await tester.drag(find.byType(RobotFace), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(find.text('Phòng ngủ'), findsOneWidget);
    expect(find.text('Phòng khách'), findsNothing);
    expect(find.byKey(const Key('device-2')), findsOneWidget);
    expect(find.byKey(const Key('device-menu-2')), findsOneWidget);

    await tester.drag(find.byType(RobotFace), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(find.text('Phòng khách'), findsOneWidget);
  });

  testWidgets('dots choose a robot without swiping', (tester) async {
    await open(tester);
    await tester.ensureVisible(find.byKey(const Key('device-dot-2')));
    await tester.tap(find.byKey(const Key('device-dot-2')));
    await tester.pumpAndSettle();
    expect(find.text('Phòng ngủ'), findsOneWidget);
  });

  testWidgets('a newly added robot is the one shown', (tester) async {
    await open(tester);
    await tapVisible(tester, find.byKey(const Key('dashboard-add-device')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('claim-device-id')), '3');
    await tester.enterText(find.byKey(const Key('claim-pin-code')), '123456');
    await tapVisible(tester, find.byKey(const Key('claim-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Robot mới'), findsOneWidget);
    expect(find.byKey(const Key('device-3')), findsOneWidget);
  });
}
