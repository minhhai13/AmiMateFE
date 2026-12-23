import 'package:amimate/features/chat_log/application/merge_chats.dart';
import 'package:amimate/features/chat_log/data/models/chat_summary.dart';
import 'package:amimate/features/chat_log/data/models/cursor_page.dart';
import 'package:flutter_test/flutter_test.dart';

ChatSummary chat(int id, {int? count = 2}) => ChatSummary(
  chatId: id,
  occurredAt: DateTime.utc(2026),
  messageCount: count,
);

List<ChatSummary> chats(int from, int to) => [
  for (var id = from; id >= to; id--) chat(id),
];

void main() {
  List<int> ids(({List<ChatSummary> items, bool hasMore}) r) =>
      r.items.map((c) => c.chatId).toList();

  test('new chats go on top and existing ones are updated', () {
    final merged = mergeFirstPage(
      [chat(3, count: null), chat(2), chat(1)],
      false,
      CursorPage(items: [chat(4), chat(3, count: 6), chat(2)], hasMore: true),
    );
    expect(ids(merged), [4, 3, 2, 1]);
    expect(merged.items[1].messageCount, 6);
    expect(merged.hasMore, isFalse);
  });

  test('no overlap with hasMore replaces the whole list', () {
    final merged = mergeFirstPage(
      chats(30, 1),
      false,
      CursorPage(items: chats(70, 41), hasMore: true),
    );
    expect(ids(merged), [for (var id = 70; id >= 41; id--) id]);
    expect(merged.hasMore, isTrue);
  });

  test('keeps older loaded chats and their hasMore when overlapping', () {
    final page = CursorPage(items: chats(62, 33), hasMore: true);
    for (final hasMore in [true, false]) {
      final merged = mergeFirstPage(chats(60, 1), hasMore, page);
      expect(ids(merged), [for (var id = 62; id >= 1; id--) id]);
      expect(merged.hasMore, hasMore);
    }
  });

  test('a page without more is the complete list', () {
    final merged = mergeFirstPage(
      chats(9, 1),
      true,
      CursorPage(items: chats(5, 4), hasMore: false),
    );
    expect(ids(merged), [5, 4]);
    expect(merged.hasMore, isFalse);
  });

  test('page reaching below the loaded chats brings its own hasMore', () {
    final merged = mergeFirstPage(
      chats(40, 38),
      false,
      CursorPage(items: chats(40, 11), hasMore: true),
    );
    expect(ids(merged).last, 11);
    expect(merged.hasMore, isTrue);
  });
}
