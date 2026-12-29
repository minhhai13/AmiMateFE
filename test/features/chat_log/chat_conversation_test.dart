import 'package:amimate/core/network/dio_provider.dart';
import 'package:amimate/features/chat_log/application/chat_conversation_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/chat_test_app.dart';
import '../../support/fake_api.dart';

const messages = 'GET devices/24/chats/9/messages';

void main() {
  final view = find.byKey(const Key('chat-conversation-messages'));
  final refreshButton = find.byKey(const Key('chat-conversation-refresh'));

  /// [count] tin, mỗi trang 50 tin mới nhất trước, như Backend.
  FakeApi conversation(int count) => FakeApi((r) {
    final newest = (r.queryParameters['before'] as int? ?? count + 1) - 1;
    final oldest = newest - 49 < 1 ? 1 : newest - 49;
    return ok(
      pageJson([
        for (var id = newest; id >= oldest; id--) messageJson(id),
      ], hasMore: oldest > 1),
    );
  });

  testWidgets(
    'newest message is at the bottom, each message has its own bubble and time',
    (tester) async {
      final api = FakeApi(
        (_) => ok(
          pageJson([
            {
              ...messageJson(2, content: 'Chào bạn'),
              'createdAt': DateTime(
                2026,
                10,
                25,
                8,
                13,
              ).toUtc().toIso8601String(),
            },
            {
              ...messageJson(1, content: 'Xin chào'),
              'createdAt': DateTime(
                2026,
                10,
                25,
                8,
                5,
              ).toUtc().toIso8601String(),
            },
          ]),
        ),
      );
      final app = ChatTestApp(tester, api);
      await app.start();
      await app.openChat(9);

      final child = tester.getRect(find.byKey(const Key('message-1')));
      final robot = tester.getRect(find.byKey(const Key('message-2')));
      expect(child.bottom, lessThanOrEqualTo(robot.top));
      expect(
        child.center.dx,
        greaterThan(robot.center.dx),
      ); // người dùng bên phải
      expect(find.text('08:05'), findsOneWidget);
      expect(find.text('08:13'), findsOneWidget);
    },
  );

  testWidgets('scrolling up loads older messages with before = oldest id', (
    tester,
  ) async {
    final api = conversation(120);
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);
    expect(find.text('Tin 120'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      await tester.drag(view, const Offset(0, 9000));
      await tester.pumpAndSettle();
    }
    expect(find.text('Tin 1'), findsOneWidget);
    expect(api.calls, [messages, '$messages?before=71', '$messages?before=21']);
  });

  testWidgets('load failure shows "Thử lại" and retry works', (tester) async {
    final api = FakeApi((_) => failure(502, 'Không thể tải dữ liệu.'));
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);
    expect(find.text('Không thể tải dữ liệu.'), findsOneWidget);

    final reply = Completer<FakeReply>();
    api.handler = (_) => reply.future;
    await tester.tap(find.text('Thử lại'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Thử lại'), findsNothing); // không bấm được hai lần
    reply.complete(ok(pageJson([messageJson(1)])));
    await tester.pumpAndSettle();
    expect(find.text('Tin 1'), findsOneWidget);
    expect(api.calls, [messages, messages]);
  });

  testWidgets('empty content is not shown', (tester) async {
    final api = FakeApi(
      (_) => ok(
        pageJson([
          messageJson(3),
          messageJson(2, content: ''),
          messageJson(1, content: ' \n'),
        ]),
      ),
    );
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);
    expect(find.byKey(const Key('message-3')), findsOneWidget);
    expect(find.byKey(const Key('message-2')), findsNothing);
    expect(find.byKey(const Key('message-1')), findsNothing);
    expect(find.textContaining('Không có nội dung'), findsNothing);
  });

  testWidgets('opening the same chat again shows it at once and refreshes', (
    tester,
  ) async {
    final api = conversation(3);
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);
    expect(api.calls, [messages]);
    await app.back();

    final later = Completer<FakeReply>();
    api.handler = (_) => later.future;
    unawaited(app.router.push('/devices/24/logs/9'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Tin 3'), findsOneWidget);
    expect(api.calls, [messages, messages]);
    later.complete(ok(pageJson([messageJson(4), messageJson(3)])));
    await tester.pumpAndSettle();
    expect(find.text('Tin 4'), findsOneWidget);
    expect(find.text('Tin 1'), findsNothing); // máy chủ báo đã hết tin cũ hơn
  });

  testWidgets('growing robot message replaces the old text', (tester) async {
    var said = 'Vì ánh sáng xanh';
    final api = FakeApi(
      (_) => ok(pageJson([messageJson(2, content: said), messageJson(1)])),
    );
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);
    said = 'Vì ánh sáng xanh bị tán xạ nhiều hơn.';
    await tester.tap(refreshButton);
    // Không pumpAndSettle: robot chớp mắt ngẫu nhiên có thể kéo quá 3 giây chờ của nút.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text(said), findsOneWidget);
    expect(find.text('Vì ánh sáng xanh'), findsNothing);
    expect(find.byKey(const Key('message-2')), findsOneWidget);
    await tester.tap(refreshButton);
    await tester.pumpAndSettle();
    expect(find.text('Vừa cập nhật'), findsOneWidget);
    expect(api.calls, [messages, messages]);
  });

  testWidgets('silent refresh error shows nothing, by hand it does', (
    tester,
  ) async {
    final api = conversation(3);
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);
    await app.back();
    api.handler = (_) => failure(503, 'Máy chủ bận.');
    await app.openChat(9);
    expect(find.text('Tin 3'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await tester.tap(refreshButton);
    await tester.pumpAndSettle();
    expect(find.text('Máy chủ bận.'), findsOneWidget);
    expect(find.text('Tin 3'), findsOneWidget);
  });

  Map<String, Object?> saidAgo(int id, Duration ago, {String? content}) => {
    ...messageJson(id, content: content ?? 'Tin $id'),
    'createdAt': DateTime.now().toUtc().subtract(ago).toIso8601String(),
  };

  testWidgets('a conversation still going updates itself every second', (
    tester,
  ) async {
    var items = [saidAgo(1, const Duration(seconds: 5))];
    final api = FakeApi((_) => ok(pageJson(items)));
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);

    items = [saidAgo(2, Duration.zero, content: 'Chào'), ...items];
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Chào').hitTestable(), findsOneWidget);

    items = [
      saidAgo(2, Duration.zero, content: 'Chào bạn nhé'),
      ...items.skip(1),
    ];
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Chào bạn nhé'), findsOneWidget);

    // Lỗi mạng giữa chừng thì im lặng rồi tự thử tiếp.
    api.handler = (_) => failure(503, 'Máy chủ bận.');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    items = [saidAgo(3, Duration.zero), ...items];
    api.handler = (_) => ok(pageJson(items));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Tin 3'), findsOneWidget);

    // Tự cập nhật không tính vào 3 giây chờ của nút bấm.
    await tester.tap(refreshButton);
    await tester.pumpAndSettle();
    expect(find.text('Chưa có gì mới'), findsOneWidget);
    await app.back();
  });

  testWidgets('a finished conversation does not update itself', (tester) async {
    final api = FakeApi(
      (_) => ok(pageJson([saidAgo(1, const Duration(minutes: 4))])),
    );
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(api.calls, [messages]);
  });

  testWidgets('no self update when leaving, in background, or still waiting', (
    tester,
  ) async {
    final items = [saidAgo(1, Duration.zero)];
    final api = FakeApi((_) => ok(pageJson(items)));
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);

    final slow = Completer<FakeReply>();
    api.handler = (_) => slow.future;
    api.requests.clear();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(api.calls, [messages]); // lần trước chưa xong thì không gọi chồng
    api.handler = (_) => ok(pageJson(items));
    slow.complete(ok(pageJson(items)));
    await tester.pumpAndSettle();

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    api.requests.clear();
    await tester.pump(const Duration(seconds: 3));
    expect(api.calls, isEmpty);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(api.calls, isNotEmpty);

    await app.back();
    api.requests.clear();
    await tester.pump(const Duration(seconds: 3));
    expect(api.calls, isEmpty);
  });

  testWidgets('chat deleted elsewhere closes the screen', (tester) async {
    var deleted = false;
    final api = FakeApi((r) {
      if (!r.path.endsWith('messages')) {
        return ok(pageJson([if (!deleted) chatJson(9), chatJson(8)]));
      }
      return deleted
          ? failure(404, 'Không tìm thấy')
          : ok(pageJson([messageJson(2), messageJson(1)]));
    });
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();
    await tester.tap(find.byKey(const Key('chat-tile-9')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('message-menu-2')));
    await tester.pumpAndSettle(); // bảng báo cáo đang mở
    deleted = true;
    unawaited(
      app.container
          .read(chatConversationProvider((deviceId: '24', chatId: 9)).notifier)
          .refresh()
          .then((_) {}, onError: (_) {}),
    );
    await tester.pumpAndSettle();
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('Cuộc trò chuyện này không còn nữa'), findsOneWidget);
    expect(find.byKey(const Key('chat-tile-8')), findsOneWidget);
    expect(find.byKey(const Key('chat-tile-9')), findsNothing);
    expect(view, findsNothing);
  });

  testWidgets('reading position does not jump', (tester) async {
    var count = 60;
    var newest = 'Tin 60';
    final api = FakeApi((r) {
      final top = (r.queryParameters['before'] as int? ?? count + 1) - 1;
      return ok(
        pageJson([
          for (var id = top; id > top - 50 && id > 0; id--)
            messageJson(id, content: id == 60 ? newest : 'Tin $id'),
        ], hasMore: top > 50),
      );
    });
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);
    double topOf(int id) =>
        tester.getTopLeft(find.byKey(Key('message-$id'))).dy;

    for (final offset in [120.0, 900.0]) {
      await tester.drag(view, Offset(0, offset));
      await tester.pumpAndSettle();
      final watched = [
        for (var id = 1; id <= count; id++)
          if (find
              .byKey(Key('message-$id'))
              .hitTestable()
              .evaluate()
              .isNotEmpty)
            id,
      ][1];
      final before = topOf(watched);
      newest = '$newest rồi robot nói thêm một câu thật dài ' * 3;
      count += 7;
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(refreshButton);
      await tester.pumpAndSettle();
      expect(topOf(watched), moreOrLessEquals(before), reason: '$offset');
    }

    for (var i = 0; i < 4; i++) {
      await tester.drag(view, const Offset(0, -9000));
      await tester.pumpAndSettle();
    }
    expect(find.text('Tin 74'), findsOneWidget); // vẫn xuống được tin mới nhất

    count += 1; // đang ở cuối thì tin mới hiện ra luôn
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(refreshButton);
    await tester.pumpAndSettle();
    expect(find.text('Tin 75').hitTestable(), findsOneWidget);
  });

  testWidgets('opening again after a failed load tries again', (tester) async {
    final api = FakeApi((_) => failure(502, 'Lỗi.'));
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);
    await app.back();
    api.handler = (_) => ok(pageJson([messageJson(1)]));
    await app.openChat(9);
    expect(find.text('Tin 1'), findsOneWidget);
    expect(api.calls, [messages, messages]);
  });

  testWidgets('failure while loading older keeps current messages', (
    tester,
  ) async {
    final api = conversation(60);
    final normal = api.handler;
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);
    api.handler = (_) => failure(503, 'Máy chủ bận.');
    await tester.drag(view, const Offset(0, 9000));
    await tester.pumpAndSettle();
    await tester.drag(view, const Offset(0, 9000));
    await tester.pumpAndSettle();
    expect(find.text('Tin 11'), findsOneWidget);
    expect(find.textContaining('Máy chủ bận.'), findsOneWidget);

    api.handler = normal;
    await tester.tap(find.textContaining('Máy chủ bận.'));
    await tester.pumpAndSettle();
    await tester.drag(view, const Offset(0, 9000));
    await tester.pumpAndSettle();
    expect(find.text('Tin 1'), findsOneWidget);
  });

  testWidgets('a chat id that is not a number shows an error', (tester) async {
    final api = conversation(1);
    final app = ChatTestApp(tester, api);
    await app.start();
    app.router.push('/devices/24/logs/abc');
    await tester.pumpAndSettle();
    expect(find.text('Không tìm thấy đoạn chat này.'), findsOneWidget);
    expect(api.calls, isEmpty);
  });

  testWidgets('a chat with only blank messages says so and loads older', (
    tester,
  ) async {
    final api = FakeApi((_) => ok(pageJson([messageJson(1, content: ' ')])));
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);
    expect(find.text('Đoạn chat này không có nội dung.'), findsOneWidget);
    await app.back();

    api.handler = (r) => ok(
      r.queryParameters.isEmpty
          ? pageJson([messageJson(5, content: '')], hasMore: true)
          : pageJson([messageJson(4)]),
    );
    await app.openChat(7);
    expect(find.text('Tin 4'), findsOneWidget);
  });

  testWidgets('screen readers hear who is talking', (tester) async {
    final handle = tester.ensureSemantics();
    final api = conversation(2);
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);
    expect(find.bySemanticsLabel(RegExp(r'^Bạn\nTin 1')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Robot\nTin 2')), findsOneWidget);
    handle.dispose();
  });

  test('older messages of a dropped conversation cannot come back', () async {
    final older = Completer<FakeReply>();
    var newest = 60;
    final api = FakeApi(
      (r) => r.queryParameters.isEmpty
          ? ok(pageJson([messageJson(newest)], hasMore: true))
          : older.future,
    );
    final container = ProviderContainer(
      overrides: [dioProvider.overrideWithValue(api.dio)],
    );
    addTearDown(container.dispose);
    final provider = chatConversationProvider((deviceId: '24', chatId: 9));
    container.listen(provider, (_, _) {});
    await container.read(provider.future);
    final late = container.read(provider.notifier).loadOlder();
    newest = 62;
    container.invalidate(provider);
    await container.read(provider.future);
    older.complete(ok(pageJson([messageJson(59)])));
    await late;
    expect(
      container.read(provider).requireValue.items.map((m) => m.messageId),
      [62],
    );
  });

  test('more than one page of new messages leaves no gap', () async {
    var newest = 60;
    final api = FakeApi((r) {
      final top = (r.queryParameters['before'] as int? ?? newest + 1) - 1;
      return ok(
        pageJson([
          for (var id = top; id > top - 50 && id > 0; id--) messageJson(id),
        ], hasMore: top > 50),
      );
    });
    final container = ProviderContainer(
      overrides: [dioProvider.overrideWithValue(api.dio)],
    );
    addTearDown(container.dispose);
    final provider = chatConversationProvider((deviceId: '24', chatId: 9));
    container.listen(provider, (_, _) {});
    await container.read(provider.future);
    final controller = container.read(provider.notifier);
    List<int> ids() => [
      for (final m in container.read(provider).requireValue.items) m.messageId,
    ];
    List<int> down(int from, int to) => [
      for (var id = from; id >= to; id--) id,
    ];

    await controller.loadOlder();
    newest = 70;
    expect(await controller.refresh(), isTrue);
    expect(ids(), down(70, 1)); // tin cũ đã tải vẫn còn
    expect(await controller.refresh(), isFalse);

    newest = 200;
    await controller.refresh();
    expect(ids(), down(200, 151));
    for (var i = 0; i < 3; i++) {
      await controller.loadOlder();
    }
    expect(ids(), down(200, 1));
  });
}
