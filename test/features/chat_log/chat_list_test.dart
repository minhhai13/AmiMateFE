import 'dart:async';

import 'package:amimate/app.dart';
import 'package:amimate/core/network/auth_interceptor.dart';
import 'package:amimate/core/network/dio_provider.dart';
import 'package:amimate/core/storage/token_storage.dart';
import 'package:amimate/features/auth/application/auth_controller.dart';
import 'package:amimate/features/chat_log/application/chat_conversation_controller.dart';
import 'package:amimate/features/chat_log/application/chat_list_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_test_helpers.dart';
import '../../support/chat_test_app.dart';
import '../../support/fake_api.dart';

const list = 'GET devices/24/chats';
const autoSync = 'POST devices/24/sync?auto=true';
const manualSync = 'POST devices/24/sync?auto=false';

void main() {
  final tile = find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('chat-tile-'),
  );
  Finder chatTile(int id) => find.byKey(Key('chat-tile-$id'));
  final syncButton = find.byKey(const Key('chat-history-sync'));

  testWidgets('shows stored chats first, then syncs once with auto=true', (
    tester,
  ) async {
    final syncing = Completer<FakeReply>();
    final api = FakeApi(
      (r) => r.method == 'POST' ? syncing.future : ok(pageJson([chatJson(1)])),
    );
    final app = ChatTestApp(tester, api);
    await app.start();
    unawaited(app.router.push('/devices/24/logs'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(chatTile(1), findsOneWidget);
    expect(api.calls, [list, autoSync]);

    syncing.complete(
      ok(syncJson('UPDATED', newChats: 1, chats: [chatJson(2), chatJson(1)])),
    );
    await tester.pumpAndSettle();
    expect(tile, findsNWidgets(2));
    expect(
      tester.getCenter(chatTile(2)).dy,
      lessThan(tester.getCenter(chatTile(1)).dy),
    );
    expect(find.text('Đã cập nhật'), findsOneWidget);
    expect(api.calls, [list, autoSync]);
  });

  testWidgets('entering again shows the cached list at once and syncs again', (
    tester,
  ) async {
    final api = FakeApi(
      (r) => ok(
        r.method == 'POST'
            ? syncJson('COOLDOWN', chats: [chatJson(1)])
            : pageJson([chatJson(1)]),
      ),
    );
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();
    await app.back();
    await app.openList();
    expect(chatTile(1), findsOneWidget);
    expect(api.calls, [list, autoSync, autoSync]);
  });

  testWidgets(
    'auto sync COOLDOWN shows nothing; failure keeps the list and shows a snackbar',
    (tester) async {
      var reply = ok(syncJson('COOLDOWN', chats: [chatJson(1)]));
      final api = FakeApi(
        (r) => r.method == 'POST' ? reply : ok(pageJson([chatJson(1)])),
      );
      final app = ChatTestApp(tester, api);
      await app.start();
      await app.openList();
      expect(find.byType(SnackBar), findsNothing);

      await app.back();
      reply = failure(502, 'Không thể tải dữ liệu từ Xiaozhi.');
      await app.openList();
      expect(find.text('Không thể tải dữ liệu từ Xiaozhi.'), findsOneWidget);
      expect(chatTile(1), findsOneWidget);
    },
  );

  testWidgets('auto sync with nothing new stays quiet', (tester) async {
    final api = FakeApi(
      (r) => ok(r.method == 'POST' ? syncJson('NO_CHANGE') : pageJson([])),
    );
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('pull and button both sync with auto=false', (tester) async {
    var reply = syncJson('NO_CHANGE', chats: [chatJson(1)]);
    final api = FakeApi(
      (r) => ok(r.method == 'POST' ? reply : pageJson([chatJson(1)])),
    );
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();

    await tester.tap(syncButton);
    await tester.pumpAndSettle();
    expect(find.text('Không có cuộc trò chuyện mới'), findsOneWidget);

    reply = syncJson('COOLDOWN', chats: [chatJson(1)]);
    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text('Vừa cập nhật'), findsOneWidget);
    expect(api.calls, [list, autoSync, manualSync, manualSync]);
  });

  testWidgets('returning from background on this screen auto syncs', (
    tester,
  ) async {
    final api = FakeApi(
      (r) => ok(
        r.path.endsWith('messages')
            ? pageJson([messageJson(1)])
            : r.method == 'POST'
            ? syncJson('COOLDOWN', chats: [chatJson(1)])
            : pageJson([chatJson(1)]),
      ),
    );
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();

    Future<void> leaveAndReturn() async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
    }

    await leaveAndReturn();
    expect(api.calls, [list, autoSync, autoSync]);

    await app.openChat(1);
    api.requests.clear();
    await leaveAndReturn();
    expect(api.calls, isEmpty); // đang xem đoạn chat, không phải danh sách
  });

  testWidgets('PARTIAL shows "Còn 3 đoạn chat chưa tải, kéo để thử lại"', (
    tester,
  ) async {
    final api = FakeApi(
      (r) => ok(
        r.method == 'POST'
            ? syncJson('PARTIAL', pendingChats: 3, chats: [chatJson(1)])
            : pageJson([chatJson(1)]),
      ),
    );
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();
    expect(
      find.text('Còn 3 đoạn chat chưa tải, kéo để thử lại'),
      findsOneWidget,
    );
  });

  testWidgets('background sync keeps the scroll position', (tester) async {
    final syncing = Completer<FakeReply>();
    final stored = [for (var id = 30; id >= 1; id--) chatJson(id)];
    final api = FakeApi(
      (r) => r.method == 'POST' ? syncing.future : ok(pageJson(stored)),
    );
    final app = ChatTestApp(tester, api);
    await app.start();
    unawaited(app.router.push('/devices/24/logs'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1)); // khuôn mặt thu nhỏ xong
    final watched = tester
        .widgetList(tile)
        .map((w) => w.key!)
        .firstWhere((k) => tester.getTopLeft(find.byKey(k)).dy > 200);
    final before = tester.getTopLeft(find.byKey(watched)).dy;

    syncing.complete(
      ok(
        syncJson(
          'UPDATED',
          newChats: 2,
          chats: [
            chatJson(32, title: 'Tiêu đề rất dài ' * 6),
            chatJson(31),
            ...stored,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(watched)).dy, moreOrLessEquals(before));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(chatTile(32), findsOneWidget);
  });

  testWidgets('scrolling down loads older chats with before = oldest id', (
    tester,
  ) async {
    var failOnce = true;
    final api = FakeApi((r) {
      if (r.method == 'POST') {
        return ok(
          syncJson(
            'COOLDOWN',
            hasMore: true,
            chats: [for (var id = 60; id > 30; id--) chatJson(id)],
          ),
        );
      }
      final before = r.queryParameters['before'] as int? ?? 61;
      if (before == 31 && failOnce) {
        failOnce = false;
        return failure(503, 'Máy chủ bận.');
      }
      return ok(
        pageJson([
          for (var id = before - 1; id >= before - 30; id--) chatJson(id),
        ], hasMore: before == 61),
      );
    });
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -9000));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -9000));
    await tester.pumpAndSettle();
    expect(find.textContaining('Máy chủ bận.'), findsOneWidget);
    expect(api.calls, hasLength(3)); // cuộn tiếp không tự gọi lại
    await tester.tap(find.textContaining('Máy chủ bận.'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -9000));
    await tester.pumpAndSettle();
    expect(chatTile(1), findsOneWidget);
    expect(api.calls, [list, autoSync, '$list?before=31', '$list?before=31']);
  });

  test('older page arriving after the list was replaced is dropped', () async {
    final older = Completer<FakeReply>();
    final api = FakeApi((r) {
      if (r.method == 'POST') {
        return ok(
          syncJson(
            'UPDATED',
            hasMore: true,
            chats: [for (var id = 100; id > 70; id--) chatJson(id)],
          ),
        );
      }
      return r.queryParameters.isEmpty
          ? ok(
              pageJson([
                for (var id = 60; id > 30; id--) chatJson(id),
              ], hasMore: true),
            )
          : older.future;
    });
    final container = ProviderContainer(
      overrides: [dioProvider.overrideWithValue(api.dio)],
    );
    addTearDown(container.dispose);
    container.listen(chatListProvider('24'), (_, _) {});
    await container.read(chatListProvider('24').future);
    final controller = container.read(chatListProvider('24').notifier);
    final loading = controller.loadMore();
    await controller.sync(auto: true);
    older.complete(ok(pageJson([chatJson(30)])));
    await loading;

    final state = container.read(chatListProvider('24')).requireValue;
    expect(state.items.last.chatId, 71); // không chèn chat 30 làm khuyết 31–70
    expect(state.hasMore, isTrue);
    expect(state.isLoadingMore, isFalse);
  });

  /// Mở danh sách 60 chat, chạy [scroll], trả lời đồng bộ với [newChats] chat mới, rồi cho biết
  /// chat nào đang nằm ở vị trí đầu màn hình.
  Future<(String, double)> scrollDuringSync(
    WidgetTester tester,
    int newChats,
    Future<void> Function() scroll,
  ) async {
    final syncing = Completer<FakeReply>();
    final stored = [
      for (var id = 60; id >= 1; id--)
        chatJson(id, title: id.isEven ? 'Tiêu đề rất dài ' * 5 : 'Chat $id'),
    ];
    final api = FakeApi(
      (r) => r.method == 'POST' ? syncing.future : ok(pageJson(stored)),
    );
    final app = ChatTestApp(tester, api);
    await app.start();
    unawaited(app.router.push('/devices/24/logs'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await scroll();
    syncing.complete(
      ok(
        syncJson(
          'UPDATED',
          newChats: newChats,
          chats: [
            for (var id = 60 + newChats; id > 60; id--) chatJson(id),
            ...stored,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final first = tester
        .widgetList(tile)
        .map((w) => w.key! as ValueKey<String>)
        .firstWhere((k) => tester.getTopLeft(find.byKey(k)).dy > 60);
    final result = (first.value, tester.getTopLeft(find.byKey(first)).dy);
    if (newChats > 0) {
      for (var i = 0; i < 6; i++) {
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
        await tester.pumpAndSettle();
      }
      expect(chatTile(60 + newChats), findsOneWidget);
      expect(
        find.textContaining('sẽ hiện sau khi bạn nói xong'),
        findsOneWidget,
      );
    }
    await tester.pumpWidget(const SizedBox());
    return result;
  }

  testWidgets('many new chats keep the scroll position', (tester) async {
    Future<void> scroll() async {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
      await tester.pump(const Duration(seconds: 1));
    }

    final without = await scrollDuringSync(tester, 0, scroll);
    for (final count in [1, 12, 25]) {
      final (id, dy) = await scrollDuringSync(tester, count, scroll);
      expect(id, without.$1, reason: '$count chat mới');
      expect(dy, moreOrLessEquals(without.$2), reason: '$count chat mới');
    }
  });

  testWidgets('new chats arriving during a fling do not disturb it', (
    tester,
  ) async {
    Future<void> scroll() async {
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, -500),
        2500,
      );
      await tester.pump(const Duration(milliseconds: 50));
    }

    final without = await scrollDuringSync(tester, 0, scroll);
    final (id, dy) = await scrollDuringSync(tester, 12, scroll);
    expect(id, without.$1);
    expect(dy, moreOrLessEquals(without.$2, epsilon: 0.5));
  });

  testWidgets('leaving during a fling does not block later syncs', (
    tester,
  ) async {
    final syncing = Completer<FakeReply>();
    final stored = [for (var id = 60; id >= 1; id--) chatJson(id)];
    var first = true;
    final api = FakeApi((r) {
      if (r.method != 'POST') return ok(pageJson(stored));
      if (!first) return ok(syncJson('COOLDOWN', chats: stored));
      first = false;
      return syncing.future;
    });
    final app = ChatTestApp(tester, api);
    await app.start();
    unawaited(app.router.push('/devices/24/logs'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, -500),
      3000,
    );
    syncing.complete(ok(syncJson('UPDATED', chats: stored)));
    await tester.pump(const Duration(milliseconds: 20));
    await app.back();
    await app.openList();
    expect(api.calls, [list, autoSync, autoSync]);
  });

  test(
    'a sync started before the list was dropped cannot overwrite it',
    () async {
      final syncing = Completer<FakeReply>();
      var chat = 1;
      final api = FakeApi(
        (r) => r.method == 'POST'
            ? syncing.future
            : ok(pageJson([chatJson(chat)])),
      );
      final container = ProviderContainer(
        overrides: [dioProvider.overrideWithValue(api.dio)],
      );
      addTearDown(container.dispose);
      final provider = chatListProvider('24');
      container.listen(provider, (_, _) {});
      await container.read(provider.future);
      final late = container.read(provider.notifier).sync(auto: true);
      chat = 2;
      container.invalidate(provider);
      await container.read(provider.future);
      syncing.complete(ok(syncJson('UPDATED', chats: [chatJson(1)])));
      expect(await late, isNull);
      expect(container.read(provider).requireValue.items.single.chatId, 2);
    },
  );

  testWidgets('robot removed on another phone: its chats are forgotten', (
    tester,
  ) async {
    var owned = true;
    final api = FakeApi((r) {
      if (!owned) return failure(404, 'Không tìm thấy thiết bị');
      if (r.path.endsWith('messages')) return ok(pageJson([messageJson(1)]));
      return ok(
        r.method == 'POST'
            ? syncJson('COOLDOWN', chats: [chatJson(1)])
            : pageJson([chatJson(1)]),
      );
    });
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();
    await app.openChat(1);
    await app.back();
    final container = app.container;
    const conversation = (deviceId: '24', chatId: 1);
    expect(container.exists(chatConversationProvider(conversation)), isTrue);
    owned = false;
    await tester.tap(syncButton);
    await tester.pumpAndSettle();
    expect(chatTile(1), findsNothing);
    expect(find.text('Không tìm thấy thiết bị'), findsOneWidget);
    expect(container.exists(chatConversationProvider(conversation)), isFalse);
  });

  testWidgets('sync button waits for the first load', (tester) async {
    final loading = Completer<FakeReply>();
    final api = FakeApi((r) => loading.future);
    final app = ChatTestApp(tester, api);
    await app.start();
    unawaited(app.router.push('/devices/24/logs'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(syncButton);
    await tester.pump();
    expect(api.calls, [list]);
    loading.complete(failure(503, 'Bận.'));
    await tester.pumpAndSettle();
  });

  testWidgets('messageCount null shows "Chưa tải" and is refreshed on return', (
    tester,
  ) async {
    var loaded = false;
    final api = FakeApi((r) {
      if (r.path.endsWith('messages')) {
        loaded = true;
        return ok(pageJson([messageJson(1)]));
      }
      final chat = chatJson(7, messageCount: loaded ? 1 : null);
      return ok(
        r.method == 'POST'
            ? syncJson('COOLDOWN', chats: [chat])
            : pageJson([chat]),
      );
    });
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();
    expect(find.textContaining('Chưa tải ·'), findsOneWidget);

    await tester.tap(chatTile(7));
    await tester.pumpAndSettle();
    expect(find.text('Tin 1'), findsOneWidget);
    await app.back();
    expect(find.textContaining('1 tin nhắn ·'), findsOneWidget);
    expect(api.calls.last, '$list?before=8');
  });

  testWidgets('shows "Cuộc trò chuyện sẽ hiện sau khi bạn nói xong"', (
    tester,
  ) async {
    final api = FakeApi(
      (r) => ok(r.method == 'POST' ? syncJson('NO_CHANGE') : pageJson([])),
    );
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();
    expect(
      find.text('Cuộc trò chuyện sẽ hiện sau khi bạn nói xong'),
      findsOneWidget,
    );
    expect(find.text('Chưa có cuộc trò chuyện'), findsOneWidget);
  });

  testWidgets('first load failure offers retry, which also syncs', (
    tester,
  ) async {
    var down = true;
    final api = FakeApi(
      (r) => down
          ? failure(503, 'Máy chủ đang bận.')
          : ok(
              r.method == 'POST'
                  ? syncJson('COOLDOWN', chats: [chatJson(1)])
                  : pageJson([chatJson(1)]),
            ),
    );
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();
    expect(find.text('Máy chủ đang bận.'), findsOneWidget);
    down = false;
    await tester.tap(find.byKey(const Key('chat-history-retry')));
    await tester.pumpAndSettle();
    expect(chatTile(1), findsOneWidget);
    expect(api.calls, [list, list, autoSync]);
  });

  /// Ứng dụng đầy đủ, có đăng nhập. Mỗi tài khoản có robot 24 với một chat riêng.
  Future<(FakeApi, MemoryTokenStorage)> pumpFullApp(
    WidgetTester tester, {
    int syncStatus = 200,
  }) async {
    final storage = MemoryTokenStorage(token: 'jwt-a');
    late final FakeApi api;
    api = FakeApi((r) {
      if (r.path.startsWith('auth/')) {
        return ok({'token': 'jwt-b', 'expiresInSeconds': 60});
      }
      final secondUser = storage.token == 'jwt-b';
      final chat = chatJson(
        secondUser ? 2 : 1,
        title: secondUser ? 'Chat của B' : 'Chat của A',
      );
      if (r.path == 'devices') {
        return ok([
          {
            'deviceId': '24',
            'name': 'Mimi',
            'createdAt': '2026-10-13T09:00:00Z',
            'claimedAt': '2026-10-13T09:00:00Z',
          },
        ]);
      }
      if (r.path.endsWith('messages')) {
        return ok(pageJson([messageJson(1, content: 'Lời của A')]));
      }
      if (r.method == 'POST') {
        return syncStatus == 200
            ? ok(syncJson('COOLDOWN', chats: [chat]))
            : failure(syncStatus, 'Vui lòng liên hệ quản trị viên.');
      }
      return ok(pageJson([chat]));
    });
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
    await tester.tap(find.byKey(const Key('device-24')));
    await tester.pumpAndSettle();
    return (api, storage);
  }

  testWidgets('503 from the server does not sign the user out', (tester) async {
    await pumpFullApp(tester, syncStatus: 503);
    expect(find.text('Vui lòng liên hệ quản trị viên.'), findsOneWidget);
    expect(find.text('Chat của A'), findsOneWidget);
  });

  testWidgets(
    'signing out clears cached chats before another account signs in',
    (tester) async {
      final (api, _) = await pumpFullApp(tester);
      await tester.tap(chatTile(1));
      await tester.pumpAndSettle();
      expect(find.text('Lời của A'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      const conversation = (deviceId: '24', chatId: 1);
      expect(container.exists(chatListProvider('24')), isTrue);
      expect(container.exists(chatConversationProvider(conversation)), isTrue);

      await container.read(authControllerProvider.notifier).signOut();
      await tester.pumpAndSettle();
      expect(container.exists(chatListProvider('24')), isFalse);
      expect(container.exists(chatConversationProvider(conversation)), isFalse);

      await tester.enterText(find.byType(TextFormField).first, 'b@example.com');
      await tester.enterText(find.byType(TextFormField).last, 'password1');
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      api.handler = (_) => Completer<FakeReply>().future; // mạng đứng hẳn
      await tester.tap(find.byKey(const Key('device-24')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Chat của A'), findsNothing);
      expect(find.byKey(const Key('chat-history-loading')), findsOneWidget);
    },
  );
}
