import 'package:amimate/core/network/dio_provider.dart';
import 'package:amimate/features/chat_log/application/chat_conversation_controller.dart';
import 'package:amimate/features/chat_log/application/chat_list_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/chat_test_app.dart';
import '../../support/fake_api.dart';

const messages = 'GET devices/24/chats/9/messages';

void main() {
  final view = find.byKey(const Key('chat-conversation-messages'));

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

  testWidgets('there is no refresh indicator and no sync button', (
    tester,
  ) async {
    final api = conversation(3);
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);
    expect(find.byType(RefreshIndicator), findsNothing);
    expect(find.byIcon(Icons.sync), findsNothing);
    await tester.fling(view, const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(api.calls, [messages]);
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

  testWidgets('opening the same chat again makes no request', (tester) async {
    final api = conversation(3);
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);
    await app.back();
    await app.openChat(9);
    expect(find.text('Tin 3'), findsOneWidget);
    expect(api.calls, [messages]);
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

  testWidgets('changed messageCount in the list makes the chat reload once', (
    tester,
  ) async {
    var count = 2;
    final api = FakeApi((r) {
      if (r.path.endsWith('messages')) {
        return ok(
          pageJson([for (var id = count; id >= 1; id--) messageJson(id)]),
        );
      }
      final chat = chatJson(9, messageCount: count);
      return ok(
        r.method == 'POST'
            ? syncJson('COOLDOWN', chats: [chat])
            : pageJson([chat]),
      );
    });
    final app = ChatTestApp(tester, api);
    int opened() => api.calls.where((c) => c == messages).length;
    await app.start();
    await app.openList();
    await app.openChat(9);
    await app.back();
    expect(opened(), 1);

    count = 3;
    await tester.tap(find.byKey(const Key('chat-history-sync')));
    await tester.pumpAndSettle();
    await app.openChat(9);
    expect(find.text('Tin 3'), findsOneWidget);
    expect(opened(), 2);
    await app.back();
    await app.openChat(9);
    expect(opened(), 2);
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

  /// Chat 9 đã mở và giữ trong RAM; chat 8 chưa tải.
  (FakeApi, void Function(int), void Function()) twoChats() {
    var count = 2;
    var down = false;
    final api = FakeApi((r) {
      if (r.path.endsWith('9/messages')) {
        return down
            ? failure(502, 'Lỗi.')
            : ok(
                pageJson([for (var id = count; id >= 1; id--) messageJson(id)]),
              );
      }
      if (r.path.endsWith('messages')) return ok(pageJson([messageJson(1)]));
      final chats = [
        chatJson(9, messageCount: count),
        chatJson(8, messageCount: null),
      ];
      return ok(
        r.method == 'POST'
            ? syncJson('COOLDOWN', chats: chats)
            : pageJson(chats),
      );
    });
    return (api, (n) => count = n, () => down = true);
  }

  testWidgets('count changed while reloading another chat is not missed', (
    tester,
  ) async {
    final (api, setCount, _) = twoChats();
    // Đọc lại từ chat 8 trở xuống không chứa chat 9, nên trả cả danh sách để giả trường hợp xấu.
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();
    await app.openChat(9);
    await app.back();
    setCount(3);
    await tester.tap(find.byKey(const Key('chat-tile-8')));
    await tester.pumpAndSettle();
    await app.back();
    await app.openChat(9);
    expect(find.text('Tin 3'), findsOneWidget);
  });

  testWidgets('open chat stays readable when its reload fails', (tester) async {
    final (api, setCount, goDown) = twoChats();
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();
    await app.openChat(9);
    setCount(3);
    goDown();
    unawaited(
      app.container.read(chatListProvider('24').notifier).sync(auto: true),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tin 2'), findsOneWidget);
    expect(find.text('Thử lại'), findsNothing);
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
}
