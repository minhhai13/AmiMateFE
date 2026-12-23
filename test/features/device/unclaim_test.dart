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
  final keep = find.byKey(const Key('unclaim-keep'));
  final erase = find.byKey(const Key('unclaim-delete'));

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

  Future<void> choose(WidgetTester tester, Finder option) async {
    await tester.ensureVisible(option);
    await tester.tap(option);
    await tester.pumpAndSettle();
  }

  Future<void> openAndKeep(WidgetTester tester) async {
    await openDialog(tester);
    await choose(tester, keep);
  }

  FakeReply progress(int remaining) =>
      ok({'done': remaining == 0, 'remaining': remaining});

  testWidgets('card shows claimedAt', (tester) async {
    await pumpApp(tester);
    expect(find.textContaining('Đã kết nối 20 thg 12, 2026'), findsOneWidget);
    expect(find.textContaining('07:05'), findsOneWidget);
  });

  testWidgets('nothing is chosen in advance and both choices are explained', (
    tester,
  ) async {
    await pumpApp(tester);
    await openDialog(tester);
    expect(find.textContaining('không thể khôi phục'), findsOneWidget);
    expect(
      find.textContaining('Người liên kết robot sau sẽ xem được'),
      findsOneWidget,
    );
    await tester.enterText(password, 'password1');
    expect(
      tester
          .widget<ButtonStyleButton>(
            find.descendant(of: submit, matching: find.byType(TextButton)),
          )
          .enabled,
      isFalse,
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(api.calls, ['GET devices']);

    await tester.enterText(password, '');
    await choose(tester, keep);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập mật khẩu.'), findsOneWidget);
    expect(api.calls, ['GET devices']);
  });

  testWidgets('erasing continues over several rounds and shows progress', (
    tester,
  ) async {
    final replies = [progress(35), progress(12), progress(0)];
    var gate = Completer<void>();
    onUnclaim = (_) async {
      await gate.future;
      final reply = replies.removeAt(0);
      owned = replies.isNotEmpty;
      return reply;
    };
    await pumpApp(tester);
    await openDialog(tester);
    await choose(tester, erase);
    await tester.enterText(password, 'password1');
    await tester.tap(submit);
    await tester.pump(const Duration(milliseconds: 50));
    for (final text in ['còn 35 mục', 'còn 12 mục']) {
      final next = Completer<void>();
      final current = gate;
      gate = next;
      current.complete();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining(text), findsOneWidget);
    }
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Chưa có thiết bị nào'), findsOneWidget);
    final sent = api.requests.where((r) => r.path.endsWith('unclaim'));
    expect(sent, hasLength(3));
    expect(sent.first.data, {'password': 'password1', 'deleteHistory': true});
  });

  testWidgets('no progress stops with an error instead of looping', (
    tester,
  ) async {
    onUnclaim = (_) => progress(7);
    await pumpApp(tester);
    await openDialog(tester);
    await choose(tester, erase);
    await tester.enterText(password, 'password1');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.textContaining('Chưa xóa xong'), findsOneWidget);
    expect(api.calls.where((c) => c.contains('unclaim')), hasLength(4));
    onUnclaim = (_) {
      owned = false;
      return progress(0);
    };
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Chưa có thiết bị nào'), findsOneWidget);
  });

  testWidgets('stop ends after the current round and keeps the robot', (
    tester,
  ) async {
    var remaining = 500;
    onUnclaim = (_) async {
      await Future<void>.delayed(const Duration(seconds: 1));
      return progress(remaining -= 10);
    };
    await pumpApp(tester);
    await openDialog(tester);
    await choose(tester, erase);
    await tester.enterText(password, 'password1');
    await tester.tap(submit);
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pump();
    await tester.tap(find.byKey(const Key('erase-stop')));
    await tester.pump();
    expect(find.text('Đang dừng...'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Phần đã xóa không thể khôi phục'),
      findsOneWidget,
    );
    expect(api.calls.where((c) => c.contains('unclaim')), hasLength(3));
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(find.text('Mimi'), findsOneWidget);
  });

  testWidgets(
    'wrong password shows the server message and keeps the user signed in',
    (tester) async {
      onUnclaim = (_) => failure(400, 'Mật khẩu không đúng');
      await pumpApp(tester);
      await openAndKeep(tester);
      await tester.enterText(password, 'sai');
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Mật khẩu không đúng'), findsOneWidget);
      expect(password, findsOneWidget);
      expect(storage.token, 'jwt');
      expect(api.requests.last.path, 'devices/24/unclaim');
      expect(api.requests.last.data, {
        'password': 'sai',
        'deleteHistory': false,
      });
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

    await openAndKeep(tester);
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
    await openAndKeep(tester);
    await tester.enterText(password, 'password1');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.textContaining('Không thể kết nối máy chủ'), findsOneWidget);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Chưa có thiết bị nào'), findsOneWidget);
    expect(
      find.text('Robot không còn liên kết với tài khoản này.'),
      findsOneWidget,
    );
  });

  testWidgets('a busy robot is retried between rounds', (tester) async {
    final replies = [
      progress(9),
      failure(409, 'Robot đang được cập nhật.'),
      failure(409, 'Robot đang được cập nhật.'),
      progress(0),
    ];
    onUnclaim = (_) {
      final reply = replies.removeAt(0);
      owned = replies.isNotEmpty;
      return reply;
    };
    await pumpApp(tester);
    await openDialog(tester);
    await choose(tester, erase);
    await tester.enterText(password, 'password1');
    await tester.tap(submit);
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(replies, isEmpty);
    expect(find.text('Chưa có thiết bị nào'), findsOneWidget);
  });

  testWidgets('cannot submit twice or close while waiting', (tester) async {
    final reply = Completer<FakeReply>();
    onUnclaim = (_) => reply.future;
    await pumpApp(tester);
    await openAndKeep(tester);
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
    await openAndKeep(tester);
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
    await openAndKeep(tester);
    await tester.enterText(password, 'password1');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(api.calls.where((c) => c.contains('unclaim')), hasLength(1));
    expect(find.text('Chưa có thiết bị nào'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
