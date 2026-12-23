import 'dart:async';

import 'package:amimate/app.dart';
import 'package:amimate/core/network/dio_provider.dart';
import 'package:amimate/core/storage/token_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_test_helpers.dart';
import '../../support/fake_api.dart';

Map<String, Object?> _device(String name) => {
  'deviceId': '24',
  'name': name,
  'createdAt': '2026-01-02T09:00:00Z',
  'claimedAt': '2026-01-03T09:00:00Z',
};

void main() {
  late FakeApi api;
  late FutureOr<FakeReply> Function(RequestOptions) onRename;

  final pencil = find.byKey(const Key('device-rename'));
  final field = find.byKey(const Key('rename-name'));
  final submit = find.byKey(const Key('rename-submit'));

  Iterable<RequestOptions> renames() =>
      api.requests.where((r) => r.method == 'PATCH');

  Future<void> open(WidgetTester tester) async {
    onRename = (r) => ok(_device((r.data as Map)['name'] as String));
    api = FakeApi((r) {
      if (r.method == 'PATCH') return onRename(r);
      if (r.path == 'devices') return ok([_device('Mimi')]);
      return ok(r.method == 'POST' ? syncJson('COOLDOWN') : pageJson([]));
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(
            MemoryTokenStorage(token: 'jwt'),
          ),
          dioProvider.overrideWithValue(api.dio),
        ],
        child: const AmiMateApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('device-24')));
    await tester.pumpAndSettle();
    await tester.tap(pencil);
    await tester.pumpAndSettle();
  }

  testWidgets('renames here and on the device list', (tester) async {
    await open(tester);
    expect(find.widgetWithText(TextFormField, 'Mimi'), findsOneWidget);
    final input = find.descendant(
      of: field,
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(input).autocorrect, isFalse);
    await tester.enterText(field, '  Bạn nhỏ  ');
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(renames().single.path, 'devices/24');
    expect(renames().single.data, {'name': 'Bạn nhỏ'});
    expect(field, findsNothing);
    expect(find.text('Bạn nhỏ'), findsOneWidget);
    expect(find.text('Đã đổi tên robot'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Bạn nhỏ'), findsOneWidget);
    expect(find.text('Mimi'), findsNothing);
    expect(api.calls.where((c) => c == 'GET devices'), hasLength(1));
  });

  testWidgets('checks the name, and an unchanged name calls nothing', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(field, '   ');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập tên robot.'), findsOneWidget);
    await tester.enterText(field, 'a' * 51);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Tên robot tối đa 50 ký tự.'), findsOneWidget);
    await tester.enterText(field, ' Mimi ');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(renames(), isEmpty);
  });

  testWidgets('a failure keeps the typed name, cancel keeps the old name', (
    tester,
  ) async {
    await open(tester);
    onRename = (_) => failure(500, 'Máy chủ bận');
    await tester.enterText(field, 'Bạn nhỏ');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Máy chủ bận'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Bạn nhỏ'), findsOneWidget);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(find.text('Mimi'), findsOneWidget);
  });

  testWidgets('cannot submit twice or leave while waiting', (tester) async {
    await open(tester);
    final gate = Completer<FakeReply>();
    onRename = (_) => gate.future;
    await tester.enterText(field, 'Bạn nhỏ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(submit, warnIfMissed: false);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 50));
    expect(field, findsOneWidget);
    expect(renames(), hasLength(1));
    gate.complete(ok(_device('Bạn nhỏ')));
    await tester.pumpAndSettle();
    expect(find.text('Bạn nhỏ'), findsOneWidget);
  });

  testWidgets('a very long name does not push the pencil off the screen', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(field, 'W' * 50);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(pencil.hitTestable(), findsOneWidget);
  });
}
