import 'dart:async';

import 'package:amimate/app.dart';
import 'package:amimate/core/network/auth_interceptor.dart';
import 'package:amimate/core/network/dio_provider.dart';
import 'package:amimate/core/storage/token_storage.dart';
import 'package:amimate/features/auth/application/auth_controller.dart';
import 'package:amimate/features/chat_log/application/chat_conversation_controller.dart';
import 'package:amimate/features/chat_log/application/chat_list_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_test_helpers.dart';
import '../../support/fake_api.dart';

void main() {
  late FakeApi api;
  late MemoryTokenStorage storage;
  late FutureOr<FakeReply> Function(RequestOptions) onUnclaim;
  late bool owned;

  final password = find.byKey(const Key('unclaim-password'));
  final submit = find.byKey(const Key('unclaim-submit'));

  setUp(() {
    owned = true;
    storage = MemoryTokenStorage(token: 'jwt');
    onUnclaim = (_) {
      owned = false;
      return (status: 204, body: null);
    };
    api = FakeApi((r) {
      if (r.path.endsWith('/unclaim')) return onUnclaim(r);
      if (r.path == 'devices') {
        return ok([
          if (owned)
            {
              'deviceId': '24',
              'name': 'Mimi',
              'createdAt': '2026-01-02T09:00:00Z',
              'claimedAt': DateTime(
                2026,
                12,
                20,
                7,
                5,
              ).toUtc().toIso8601String(),
            },
        ]);
      }
      if (r.path.endsWith('messages')) return ok(pageJson([messageJson(1)]));
      return ok(
        r.method == 'POST'
            ? syncJson('COOLDOWN', chats: [chatJson(1)])
            : pageJson([chatJson(1)]),
      );
    });
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          dioProvider.overrideWith((ref) {
            api.dio.interceptors.add(
              AuthInterceptor(
                tokenStorage: storage,
                onUnauthorized: () =>
                    ref.read(authControllerProvider.notifier).sessionExpired(),
              ),
            );
            return api.dio;
          }),
        ],
        child: const AmiMateApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openDialog(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('device-menu-24')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gỡ liên kết robot'));
    await tester.pumpAndSettle();
  }

  testWidgets('card shows claimedAt', (tester) async {
    await pumpApp(tester);
    expect(find.textContaining('Đã kết nối 20 thg 12, 2026'), findsOneWidget);
    expect(find.textContaining('07:05'), findsOneWidget);
  });

  testWidgets('dialog warns that the next owner can read old chats', (
    tester,
  ) async {
    await pumpApp(tester);
    await openDialog(tester);
    expect(
      find.textContaining('người liên kết robot sau sẽ xem được'),
      findsOneWidget,
    );
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập mật khẩu.'), findsOneWidget);
    expect(api.calls, ['GET devices']);
  });

  testWidgets(
    'wrong password shows the server message and keeps the user signed in',
    (tester) async {
      onUnclaim = (_) => failure(400, 'Mật khẩu không đúng');
      await pumpApp(tester);
      await openDialog(tester);
      await tester.enterText(password, 'sai');
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Mật khẩu không đúng'), findsOneWidget);
      expect(password, findsOneWidget);
      expect(storage.token, 'jwt');
      expect(api.requests.last.path, 'devices/24/unclaim');
      expect(api.requests.last.data, {'password': 'sai'});
    },
  );

  testWidgets('success removes the device and clears its cached chats', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('device-24')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-tile-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    const conversation = (deviceId: '24', chatId: 1);
    expect(container.exists(chatListProvider('24')), isTrue);
    expect(container.exists(chatConversationProvider(conversation)), isTrue);

    await openDialog(tester);
    await tester.enterText(password, 'password1');
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(find.text('Mimi'), findsNothing);
    expect(find.text('Chưa có thiết bị nào'), findsOneWidget);
    expect(find.text('Đã gỡ liên kết robot.'), findsOneWidget);
    expect(container.exists(chatListProvider('24')), isFalse);
    expect(container.exists(chatConversationProvider(conversation)), isFalse);
  });

  testWidgets('trying again after a lost answer ends well', (tester) async {
    // Lần đầu server đã gỡ nhưng mạng rớt trước khi app nhận trả lời.
    onUnclaim = (r) {
      if (!owned) return failure(404, 'Không tìm thấy thiết bị');
      owned = false;
      throw DioException.connectionError(requestOptions: r, reason: 'mất mạng');
    };
    await pumpApp(tester);
    await openDialog(tester);
    await tester.enterText(password, 'password1');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.textContaining('Không thể kết nối máy chủ'), findsOneWidget);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Chưa có thiết bị nào'), findsOneWidget);
  });

  testWidgets('cannot submit twice or close while waiting', (tester) async {
    final reply = Completer<FakeReply>();
    onUnclaim = (_) => reply.future;
    await pumpApp(tester);
    await openDialog(tester);
    await tester.enterText(password, 'password1');
    await tester.tap(submit);
    await tester.pump();
    await tester.tap(submit);
    await tester.tapAt(const Offset(5, 5));
    await tester.pump(const Duration(seconds: 1));
    expect(password, findsOneWidget);
    expect(api.calls.where((c) => c.contains('unclaim')), hasLength(1));
    reply.complete(failure(400, 'Mật khẩu không đúng'));
    await tester.pumpAndSettle();
  });

  testWidgets('password field is cleared when the dialog closes', (
    tester,
  ) async {
    await pumpApp(tester);
    await openDialog(tester);
    await tester.enterText(password, 'password1');
    expect(
      tester.widget<TextField>(find.byType(TextField)).obscureText,
      isTrue,
    );
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(password, findsNothing);
    await openDialog(tester);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    expect(api.calls, ['GET devices']);
  });

  testWidgets('keyboard and button in the same frame submit once', (
    tester,
  ) async {
    await pumpApp(tester);
    await openDialog(tester);
    await tester.enterText(password, 'password1');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(api.calls.where((c) => c.contains('unclaim')), hasLength(1));
    expect(find.text('Chưa có thiết bị nào'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
