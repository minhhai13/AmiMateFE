import 'dart:async';

import 'package:amimate/core/feel/feel.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/chat_test_app.dart';
import '../../support/fake_api.dart';
import '../../support/recording_feel.dart';

void main() {
  late List<int> stored;
  late FutureOr<FakeReply> Function(RequestOptions) onDelete;
  late bool stale;

  Finder tile(int id) => find.byKey(Key('chat-tile-$id'));

  FakeApi createApi({bool hasMore = false}) => FakeApi((r) {
    if (r.method == 'DELETE') return onDelete(r);
    final before = r.queryParameters['before'] as int?;
    final chats = [
      for (final id in stored)
        if (before == null || id < before) chatJson(id),
    ];
    final page = chats.take(30).toList();
    final more = chats.length > 30;
    return ok(
      r.method == 'POST'
          ? syncJson('COOLDOWN', chats: page, hasMore: more)
          : pageJson(page, hasMore: more),
    );
  });

  setUp(() {
    stale = false;
    stored = [3, 2, 1];
    onDelete = (r) {
      final id = int.parse(r.path.split('/').last);
      if (!stale) stored = [...stored]..remove(id);
      return (status: 204, body: null);
    };
  });

  Future<void> delete(WidgetTester tester, int id) async {
    await tester.longPress(tile(id));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-action-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-chat-confirm')));
  }

  testWidgets('long press, confirm, and the chat is gone', (tester) async {
    final api = createApi();
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();
    await tester.longPress(tile(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa cuộc trò chuyện'));
    await tester.pumpAndSettle();
    expect(find.textContaining('không thể khôi phục'), findsOneWidget);
    expect(find.textContaining('Robot có thể vẫn nhớ'), findsOneWidget);
    expect(api.calls.any((c) => c.startsWith('DELETE')), isFalse);

    await tester.tap(find.byKey(const Key('delete-chat-confirm')));
    // Thông báo tự ẩn sau 4 giây, nên phải xem trước khi chờ mọi chuyển động dừng.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Đã xóa cuộc trò chuyện'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(api.calls.last, 'DELETE devices/24/chats/2');
    expect(tile(2), findsNothing);
    expect(tile(1), findsOneWidget);
  });

  testWidgets('the three dots offer the same delete option', (tester) async {
    final api = createApi();
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();
    await tester.tap(find.byKey(const Key('chat-menu-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-action-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-chat-confirm')));
    await tester.pumpAndSettle();
    expect(api.calls.last, 'DELETE devices/24/chats/2');
    expect(tile(2), findsNothing);
  });

  testWidgets('chats below wait for the deleted one to dissolve', (
    tester,
  ) async {
    final app = ChatTestApp(tester, createApi());
    await app.start();
    await app.openList();
    final deleted = tester.getTopLeft(tile(2)).dy;
    final below = tester.getTopLeft(tile(1)).dy;

    await delete(tester, 2);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(tile(2), findsNothing);
    expect(tester.getTopLeft(tile(1)).dy, moreOrLessEquals(below, epsilon: 1));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(tile(1)).dy,
      moreOrLessEquals(deleted, epsilon: 1),
    );
  });

  testWidgets('holding and deleting each have their own sound', (tester) async {
    final app = ChatTestApp(tester, createApi());
    await app.start();
    await app.openList();
    final feel = RecordingFeel();
    await delete(tester, 2);
    await tester.pumpAndSettle();
    expect(feel.sounds, containsAllInOrder(['swipe', 'dust']));
    expect(feel.haptics, [FeelEvent.hold, FeelEvent.dust]);
  });

  testWidgets('cancel deletes nothing', (tester) async {
    final api = createApi();
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();
    await tester.longPress(tile(2));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-action-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(tile(2), findsOneWidget);
    expect(api.calls.any((c) => c.startsWith('DELETE')), isFalse);
  });

  testWidgets('failure keeps the chat and can be retried once at a time', (
    tester,
  ) async {
    final api = createApi();
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openList();
    final gone = onDelete;
    onDelete = (_) => failure(502, 'Chưa xóa xong. Vui lòng thử lại.');
    await delete(tester, 2);
    await tester.pumpAndSettle();
    expect(find.text('Chưa xóa xong. Vui lòng thử lại.'), findsOneWidget);
    expect(tile(2), findsOneWidget);

    final gate = Completer<void>();
    onDelete = (r) async {
      await gate.future;
      return gone(r);
    };
    final before = api.calls.length;
    await tester.tap(find.byKey(const Key('delete-chat-confirm')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(
      find.byKey(const Key('delete-chat-confirm')),
      warnIfMissed: false,
    );
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 50));
    expect(api.calls.length, before + 1);
    gate.complete();
    await tester.pumpAndSettle();
    expect(tile(2), findsNothing);
  });

  testWidgets('already deleted elsewhere counts as deleted', (tester) async {
    final app = ChatTestApp(tester, createApi());
    await app.start();
    await app.openList();
    onDelete = (_) => failure(404, 'Không tìm thấy đoạn chat');
    await delete(tester, 2);
    await tester.pumpAndSettle();
    expect(tile(2), findsNothing);
  });

  testWidgets('a late answer cannot bring the chat back', (tester) async {
    stale = true; // máy chủ vẫn trả danh sách cũ
    final app = ChatTestApp(tester, createApi());
    await app.start();
    await app.openList();
    await delete(tester, 2);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-history-sync')));
    await tester.pumpAndSettle();
    expect(tile(2), findsNothing);
    expect(tile(3), findsOneWidget);
  });

  testWidgets('deleting the last chat shows the empty state', (tester) async {
    stored = [1];
    final app = ChatTestApp(tester, createApi());
    await app.start();
    await app.openList();
    await delete(tester, 1);
    await tester.pumpAndSettle();
    expect(find.text('Chưa có cuộc trò chuyện'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deleting while scrolled keeps the place', (tester) async {
    stored = [for (var id = 30; id > 0; id--) id];
    final app = ChatTestApp(tester, createApi());
    await app.start();
    await app.openList();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    // Chat mới chèn phía trên, nên danh sách đang neo vào một chat đang thấy.
    stored = [32, 31, ...stored];
    await tester.tap(find.byKey(const Key('chat-history-sync')));
    await tester.pumpAndSettle();
    final visible = [
      for (var id = 32; id > 0; id--)
        if (tile(id).evaluate().isNotEmpty &&
            tester.getTopLeft(tile(id)).dy >= 60 &&
            tester.getBottomLeft(tile(id)).dy <= 600)
          id,
    ];
    final anchor = visible.first;
    final next = visible[1];
    final top = tester.getTopLeft(tile(anchor)).dy;
    await delete(tester, anchor);
    await tester.pumpAndSettle();
    expect(tile(anchor), findsNothing);
    expect(tile(next), findsOneWidget);
    expect((tester.getTopLeft(tile(next)).dy - top).abs(), lessThan(100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('older chats keep loading when deletions shorten the list', (
    tester,
  ) async {
    stored = [for (var id = 36; id > 0; id--) id];
    final app = ChatTestApp(tester, createApi());
    await app.start();
    await app.openList();
    for (var id = 36; id > 26; id--) {
      await delete(tester, id);
      await tester.pumpAndSettle();
    }
    for (var id = 26; id > 0; id--) {
      if (tile(id).evaluate().isEmpty) break;
      await delete(tester, id);
      await tester.pumpAndSettle();
    }
    expect(stored, isEmpty);
    expect(find.text('Chưa có cuộc trò chuyện'), findsOneWidget);
  });

  testWidgets('screen readers get a delete action', (tester) async {
    final handle = tester.ensureSemantics();
    final app = ChatTestApp(tester, createApi());
    await app.start();
    await app.openList();
    final node = tester.getSemantics(
      find.descendant(of: tile(2), matching: find.byType(ListTile)),
    );
    const action = CustomSemanticsAction(label: 'Xóa cuộc trò chuyện');
    tester.semantics.customAction(
      find.semantics.byPredicate((n) => n.id == node.id),
      action,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat-action-delete')), findsOneWidget);
    handle.dispose();
  });
}
